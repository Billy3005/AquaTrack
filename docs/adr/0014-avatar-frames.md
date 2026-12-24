# Avatar Frames are cosmetic, coin-only, and worn separately from the Avatar

Status: accepted (2026-12-24)

Coins ran out of things to buy: the cheapest Avatar costs 280, a new user starts with 100 and
daily Quests pay about 50 a day. The Shop now sells six Avatar Frames, drawn borders that sit
around any Avatar.

| id | Name in the app | Coins |
|---|---|---|
| `ripple` | Gợn sóng | 80 |
| `bubbles` | Bọt biển | 120 |
| `lotus` | Hồ sen | 180 |
| `coral` | San hô | 220 |
| `ice` | Băng tuyết | 260 |
| `koi` | Cá koi | 400 |

- The first frame costs less than the starting 100 coins, so everyone can buy something on day one.
- A frame changes nothing but looks. Coins still cannot buy XP, streak days or rank.
- Ids and prices live on the server (`avatar_frame_service.py`). The app holds only the names and
  the drawings (`avatar_frame.dart`, CustomPainter, no image files). A test checks the ids match.
- `users.owned_frames` stores what was bought; `users.frame_id` is the one worn, or null.
  Buying does not put a frame on: the app offers that as the next step.
- Every `/shop/frames` call returns the full state (prices, owned, worn, coins).
- Friends see the frame: `frame_id` travels next to `avatar_url` in the friends payloads.
- An app that does not know a frame id draws the Avatar without a frame.
