"""Tests for Smart Scan vision service (ADR-0005).

Behaviors under test:
- Volume = continuous container capacity x fill level (no hardcoded container table)
- Response carries estimated (physical) volume only — no effective volume
- Model ID comes from settings (VISION_MODEL), structured outputs used
- API failure -> zero-confidence fallback, never persisted to scan_history
- Successful scans persist to scan_history with the resized image saved to disk
- User corrections update the record (training data for hybrid phase)
"""

import asyncio
import base64
import io
import json
import os
import threading
import time
from types import SimpleNamespace

import pytest
from PIL import Image

from app.core.config import settings
from app.crud.scan_history import scan_history_crud
from app.schemas.vision import ScanHistoryUpdate
from app.services.vision_service import VisionService


def make_image_bytes(width=800, height=1200, fmt="JPEG"):
    img = Image.new("RGB", (width, height), (0, 120, 200))
    buf = io.BytesIO()
    img.save(buf, format=fmt)
    return buf.getvalue()


class FakeMessages:
    def __init__(self, payload=None, error=None, delay=0.0):
        self.payload = payload
        self.error = error
        self.delay = delay
        self.calls = []

    def create(self, **kwargs):
        self.calls.append(kwargs)
        if self.delay:
            time.sleep(self.delay)
        if self.error is not None:
            raise self.error
        block = SimpleNamespace(type="text", text=json.dumps(self.payload))
        return SimpleNamespace(content=[block])


class FakeClient:
    def __init__(self, payload=None, error=None, delay=0.0):
        self.messages = FakeMessages(payload=payload, error=error, delay=delay)


GOOD_PAYLOAD = {
    "container_label": "Chai nhựa 650ml",
    "container_capacity_ml": 650,
    "fill_level": 0.8,
    "liquid_type": "coffee",
    "confidence": 0.92,
}


def estimate(service, db, user, image=None, save=True):
    return asyncio.run(
        service.estimate_volume_from_image(
            image_data=image or make_image_bytes(),
            user_id=user.id,
            db=db,
            save_to_history=save,
        )
    )


def test_volume_is_capacity_times_fill(db, user):
    service = VisionService(client=FakeClient(payload=GOOD_PAYLOAD))
    result = estimate(service, db, user, save=False)

    assert result.estimated_volume_ml == 520  # 650 * 0.8
    assert result.container_capacity_ml == 650
    assert result.container_label == "Chai nhựa 650ml"
    assert result.liquid_type == "coffee"
    assert result.confidence == 0.92
    # Effective volume is Log Drink's job — must not exist on vision response
    assert not hasattr(result, "effective_volume_ml")


def test_model_and_structured_output_from_settings(db, user):
    client = FakeClient(payload=GOOD_PAYLOAD)
    service = VisionService(client=client)
    estimate(service, db, user, save=False)

    call = client.messages.calls[0]
    assert call["model"] == settings.VISION_MODEL
    assert call["output_config"]["format"]["type"] == "json_schema"


def test_out_of_range_values_are_clamped(db, user):
    payload = {
        "container_label": "x",
        "container_capacity_ml": 99999,
        "fill_level": 1.7,
        "liquid_type": "beer",  # not in enum
        "confidence": 1.4,
    }
    service = VisionService(client=FakeClient(payload=payload))
    result = estimate(service, db, user, save=False)

    assert result.container_capacity_ml == 5000
    assert result.fill_level_percent == 1.0
    assert result.confidence == 1.0
    assert result.liquid_type == "water"
    assert result.estimated_volume_ml == 5000


def test_api_error_returns_zero_confidence_and_is_not_persisted(db, user):
    service = VisionService(client=FakeClient(error=RuntimeError("api down")))
    result = estimate(service, db, user, save=True)

    assert result.confidence == 0.0
    assert result.scan_id is None
    # Fallback guesses must never pollute the training dataset
    assert scan_history_crud.get_by_user(db, user_id=user.id) == []


def test_successful_scan_persists_record_with_image(db, user, tmp_path, monkeypatch):
    monkeypatch.setattr(settings, "UPLOAD_DIRECTORY", str(tmp_path))
    service = VisionService(client=FakeClient(payload=GOOD_PAYLOAD))
    result = estimate(service, db, user, save=True)

    assert result.scan_id is not None
    records = scan_history_crud.get_by_user(db, user_id=user.id)
    assert len(records) == 1
    record = records[0]
    assert record.container_capacity_ml == 650
    assert record.estimated_volume_ml == 520
    assert record.image_path is not None
    assert os.path.exists(record.image_path)


def test_large_image_is_saved_resized(db, user, tmp_path, monkeypatch):
    monkeypatch.setattr(settings, "UPLOAD_DIRECTORY", str(tmp_path))
    service = VisionService(client=FakeClient(payload=GOOD_PAYLOAD))
    estimate(service, db, user, image=make_image_bytes(2000, 3000), save=True)

    record = scan_history_crud.get_by_user(db, user_id=user.id)[0]
    with Image.open(record.image_path) as saved:
        assert max(saved.size) <= settings.VISION_MAX_IMAGE_DIMENSION


def test_user_correction_updates_record(db, user, tmp_path, monkeypatch):
    monkeypatch.setattr(settings, "UPLOAD_DIRECTORY", str(tmp_path))
    service = VisionService(client=FakeClient(payload=GOOD_PAYLOAD))
    result = estimate(service, db, user, save=True)

    record = scan_history_crud.get(db, id=result.scan_id)
    updated = scan_history_crud.update_with_validation(
        db,
        db_obj=record,
        obj_in=ScanHistoryUpdate(user_corrected_volume_ml=300, is_validated=True),
    )

    assert updated.user_corrected_volume_ml == 300
    assert updated.is_validated is True
    assert updated.final_volume_ml == 300


def test_event_loop_stays_responsive_during_slow_inference(db, user):
    service = VisionService(client=FakeClient(payload=GOOD_PAYLOAD, delay=0.25))
    image = make_image_bytes()

    async def _run():
        started = time.monotonic()

        async def probe():
            await asyncio.sleep(0.02)
            return time.monotonic() - started

        return await asyncio.gather(
            service.estimate_volume_from_image(
                image_data=image,
                user_id=user.id,
                db=db,
                save_to_history=False,
            ),
            probe(),
        )

    result, probe_elapsed = asyncio.run(_run())
    assert result.estimated_volume_ml == 520
    # Old synchronous path froze the loop for >= 0.25s before probe could wake.
    assert probe_elapsed < 0.15


def test_save_image_off_loop_and_db_on_loop_thread(db, user, monkeypatch):
    service = VisionService(client=FakeClient(payload=GOOD_PAYLOAD))
    image = make_image_bytes()
    threads = {}

    def slow_save_image(jpeg_data, user_id):
        threads["save_image"] = threading.get_ident()
        time.sleep(0.25)
        return f"scans/{user_id}/fake.jpg"

    real_create = scan_history_crud.create_with_user

    def tracked_create(*args, **kwargs):
        threads["db"] = threading.get_ident()
        return real_create(*args, **kwargs)

    monkeypatch.setattr(service, "_save_image", slow_save_image)
    monkeypatch.setattr(scan_history_crud, "create_with_user", tracked_create)

    async def _run():
        threads["loop"] = threading.get_ident()
        started = time.monotonic()

        async def probe():
            await asyncio.sleep(0.02)
            return time.monotonic() - started

        return await asyncio.gather(
            service.estimate_volume_from_image(
                image_data=image,
                user_id=user.id,
                db=db,
                save_to_history=True,
            ),
            probe(),
        )

    result, probe_elapsed = asyncio.run(_run())
    assert result.scan_id is not None
    assert probe_elapsed < 0.15
    assert threads["save_image"] != threads["loop"]
    assert threads["db"] == threads["loop"]


def test_invalid_image_still_raises_value_error(db, user):
    service = VisionService(client=FakeClient(payload=GOOD_PAYLOAD))
    with pytest.raises(ValueError, match="Invalid image format"):
        estimate(service, db, user, image=b"not-an-image", save=False)


def test_failed_image_write_does_not_fail_scan(db, user, monkeypatch):
    def boom(*args, **kwargs):
        raise OSError("disk full")

    monkeypatch.setattr(os, "makedirs", boom)
    service = VisionService(client=FakeClient(payload=GOOD_PAYLOAD))
    result = estimate(service, db, user, save=True)

    assert result.scan_id is not None
    record = scan_history_crud.get(db, id=result.scan_id)
    assert record is not None
    assert record.image_path is None


def make_sideways_photo(with_broken_exif=False):
    """A portrait photo the way a phone stores it: lying on its side, plus a tag.

    Upright, the top half is red and the bottom half is blue.
    """
    upright = Image.new("RGB", (600, 800), (200, 0, 0))
    upright.paste((0, 0, 200), (0, 400, 600, 800))
    stored = upright.transpose(Image.Transpose.ROTATE_90)
    buf = io.BytesIO()
    if with_broken_exif:
        stored.save(buf, format="JPEG", exif=b"Exif\x00\x00not a real tag block")
    else:
        exif = Image.Exif()
        exif[0x0112] = 6  # "turn 90 degrees clockwise to view"
        exif[0x010F] = "PhoneMaker"
        stored.save(buf, format="JPEG", exif=exif)
    return buf.getvalue()


def sent_image(client):
    data = client.messages.calls[0]["messages"][0]["content"][0]["source"]["data"]
    return Image.open(io.BytesIO(base64.b64decode(data)))


def test_phone_photo_is_sent_upright(db, user):
    client = FakeClient(payload=GOOD_PAYLOAD)
    estimate(VisionService(client=client), db, user, make_sideways_photo(), save=False)

    image = sent_image(client)
    assert image.size == (600, 800)
    top, bottom = image.getpixel((300, 100)), image.getpixel((300, 700))
    assert top[0] > 150 and top[2] < 60
    assert bottom[2] > 150 and bottom[0] < 60
    # Phone details (maker, place) do not leave the server with the photo.
    assert not dict(image.getexif())


def test_photo_with_broken_tags_is_still_scanned(db, user):
    client = FakeClient(payload=GOOD_PAYLOAD)
    photo = make_sideways_photo(with_broken_exif=True)
    result = estimate(VisionService(client=client), db, user, photo, save=False)

    assert result.confidence == 0.92


def test_a_stuck_scan_ends_before_the_app_gives_up(monkeypatch):
    monkeypatch.setattr(settings, "ANTHROPIC_API_KEY", "test-key")
    client = VisionService().anthropic_client

    app_receive_timeout = 90
    attempts = client.max_retries + 1
    assert client.timeout * attempts < app_receive_timeout - 15


def test_there_is_room_for_a_model_that_thinks_first(db, user):
    client = FakeClient(payload=GOOD_PAYLOAD)
    estimate(VisionService(client=client), db, user, save=False)

    # Thinking counts toward this limit, so a tight one cuts the answer off.
    assert client.messages.calls[0]["max_tokens"] >= 2000
