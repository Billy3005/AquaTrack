import uuid

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import get_current_user_id
from app.crud.conversation import conversation_crud, conversation_session_crud
from app.crud.user import user_crud
from app.schemas.conversation import (
    ChatMessageRequest,
    ChatMessageResponse,
    ConversationHistoryResponse,
    ConversationSessionListResponse,
    MessageCreate,
    MessageResponse,
    QuickReplySchema,
)
from app.services.ai_coach_service import (
    HISTORY_MESSAGES,
    ai_coach_service,
    load_facts,
)

router = APIRouter()


@router.post("/conversation/send", response_model=ChatMessageResponse)
async def send_conversation_message(
    request: ChatMessageRequest,
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """Answer a chat message and store both sides of the exchange.

    Any `context` the client sends is ignored: older app versions fill it with
    made-up numbers, and the server already knows the real ones.
    """
    user = user_crud.get(db, id=current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Không tìm thấy tài khoản"
        )

    session = conversation_session_crud.get_or_create_session(
        db, user_id=current_user_id, session_id=request.session_id
    )
    history = conversation_crud.get_conversation_context(
        db,
        user_id=current_user_id,
        session_id=session.session_id,
        limit=HISTORY_MESSAGES,
    )
    reply = await ai_coach_service.reply(
        request.content, load_facts(db, user), list(reversed(history))
    )

    user_message, ai_message = conversation_crud.create_conversation_pair(
        db,
        user_id=current_user_id,
        session_id=session.session_id,
        user_message=MessageCreate(
            message_id=str(uuid.uuid4()),
            content=request.content,
            message_type="user",
        ),
        ai_message=MessageCreate(
            message_id=str(uuid.uuid4()),
            content=reply.text,
            message_type="ai",
            ai_message_type="general",
            quick_replies=[
                QuickReplySchema(id=str(uuid.uuid4()), text=text, action=action)
                for text, action in reply.quick_replies
            ],
        ),
    )
    return ChatMessageResponse(
        message_id=ai_message.message_id,
        session_id=session.session_id,
        user_message=MessageResponse.model_validate(user_message),
        ai_response=MessageResponse.model_validate(ai_message),
    )


@router.get("/conversation/history", response_model=ConversationHistoryResponse)
async def get_conversation_history(
    session_id: str,
    page: int = Query(1, ge=1),
    limit: int = Query(50, ge=1, le=100),
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """Page 1 holds the newest messages; every page is in time order."""
    newest_first = conversation_crud.get_messages_by_session(
        db,
        user_id=current_user_id,
        session_id=session_id,
        skip=(page - 1) * limit,
        limit=limit + 1,  # one extra tells whether an older page exists
    )
    has_more = len(newest_first) > limit
    messages = [
        MessageResponse.model_validate(message)
        for message in reversed(newest_first[:limit])
    ]
    return ConversationHistoryResponse(
        session_id=session_id,
        total_messages=len(messages),
        messages=messages,
        has_more=has_more,
        next_page=page + 1 if has_more else None,
    )


@router.get("/conversation/sessions", response_model=ConversationSessionListResponse)
async def get_conversation_sessions(
    skip: int = Query(0, ge=0),
    limit: int = Query(20, ge=1, le=50),
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """The user's conversations, most recently used first."""
    sessions = conversation_session_crud.get_sessions_by_user(
        db, user_id=current_user_id, skip=skip, limit=limit
    )
    return ConversationSessionListResponse(sessions=sessions, total_count=len(sessions))


@router.delete("/conversation/sessions/{session_id}")
async def archive_conversation_session(
    session_id: str,
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """Hide a conversation from the list."""
    session = conversation_session_crud.archive_session(
        db, user_id=current_user_id, session_id=session_id
    )
    if not session:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy cuộc trò chuyện",
        )
    return {"message": "Session archived successfully"}
