# Social Media Platform (Phases 1–4)

A modular, production-oriented Social Media and Real-Time Messaging platform built as two completely independent repositories under `social_media_platform/`:

1. **`social_media_frontend/`** — Flutter & Dart mobile client (Riverpod, GoRouter `StatefulShellRoute`, Dio with single-flight refresh, `flutter_secure_storage`, `cached_network_image`, `image_picker`, `video_player`, `file_picker`, `socket_io_client`, light/dark Material 3 design system).
2. **`social_media_backend/`** — NestJS & TypeScript modular monolith backend (PostgreSQL, TypeORM with migrations, Argon2id, JWT + refresh token rotation, Socket.IO WebSocket Gateway, Swagger, Helmet, rate limiting, versioned `/api/v1/` endpoints).

Both Social Media and Chat share one identity (`users.id` UUID), one PostgreSQL database, one JWT authentication layer, and one API/Socket.IO server.

---

## Architecture Overview

### Backend Modules (`social_media_backend/src/`)
- `health/` — Database readiness check (`GET /api/v1/health`)
- `auth/` — Registration, login (email or username), JWT access tokens, refresh token rotation + reuse revocation, logout / logout-all
- `users/` — Shared identity `users` entity, `GET /users/me`, `GET /users/search`, `GET /users/:id`
- `profiles/` — User profiles (`is_private`), computed stats (`postsCount`, `followersCount`, `followingCount`), relationship status (`followStatus`, `followsYou`)
- `media/` — Multipart upload (`POST /media/upload`), presigned S3 upload (`POST /media/presign`), ownership-verified deletion (`DELETE /media/:id`), magic-byte file verification, pluggable `local | s3 | cloudinary` storage
- `posts/` — Create, view (visibility + private account enforcement), edit, soft-delete, user profile posts (`GET /users/:id/posts`)
- `feed/` — Cursor-paginated home feed (`GET /feed?cursor=...&limit=15`) filtered by post visibility, private accounts, and accepted follows
- `likes/` — Idempotent like/unlike (`POST/DELETE /posts/:id/like`), likes list (`GET /posts/:id/likes`)
- `comments/` — Top-level comments & nested replies (`POST/GET /posts/:id/comments`, `POST /comments/:id/replies`, `PATCH/DELETE /comments/:id`)
- `follows/` — Public & private account follow workflow, accept/reject incoming requests, followers & following lists
- `bookmarks/` — Private saved posts (`POST/DELETE /posts/:id/bookmark`, `GET /users/me/bookmarks`)
- `notifications/` — In-app notifications (`NEW_MESSAGE`, likes, comments, replies, follows; `GET /notifications`, `GET /notifications/unread-count`, `PATCH /notifications/:id/read`, `PATCH /notifications/read-all`)
- `chat/` — Real-Time Chat & Messaging module:
  - Entities: `conversations`, `conversation_participants`, `messages`, `message_attachments`, `message_reactions`
  - Services: `PresenceService` (multi-device socket presence + typing viewer tracking + WS rate limiting), `ChatService` (1-to-1 canonical `direct_key` conversations, search, mute/archive/soft-delete preferences, validated chat attachments), `MessageService` (cursor pagination, idempotent `clientMessageId`, reply/edit/soft-delete, `SENT`->`DELIVERED`->`READ` receipts, reactions, privacy-aware `POST_SHARE` hydration, `NEW_MESSAGE` notification dispatch)
  - Gateway: `ChatGateway` (JWT handshake verification on Socket.IO, room sync, `connection:ready`, presence, typing, real-time messages/edits/deletes/receipts/reactions)

### Frontend Structure (`social_media_frontend/lib/`)
- `core/` — `AppConfig` (`apiBaseUrl`, `socketBaseUrl`, `resolveMediaUrl`), `Dio` + `AuthInterceptor`, `TokenStorageService`, `AppRoutes` + `GoRouter` (`StatefulShellRoute.indexedStack`), `MainScaffold` (6-tab bottom navigation: Home, Explore, Create, Chat with unread badge, Activity with unread badge, Profile), Material 3 light/dark `AppTheme`
- `features/authentication/` — Login, Register, `AuthNotifier` session restoration
- `features/feed/` — `HomeFeedScreen` (cursor infinite scroll, pull-to-refresh, optimistic like/bookmark), `ExploreScreen` (real user search + discovery grid)
- `features/posts/` — `CreatePostScreen`, `PostDetailScreen`, `PostCard` (with Share-to-Chat), `PostMediaGallery`
- `features/comments/` — `CommentsSection` (comments, nested replies, edit/delete)
- `features/follows/` — `FollowRequestsScreen` (accept/reject), `FollowListScreen` (followers/following)
- `features/bookmarks/` — `BookmarksScreen` (private saved posts)
- `features/notifications/` — `NotificationsScreen` (including `NEW_MESSAGE` tap-to-open chat thread) + unread badge counter
- `features/profiles/` — `ProfileScreen` (Follow/Requested/Following + real `Message` button starting/opening direct chat), `EditProfileScreen`
- `features/chat/` — `ChatSocketService`, `ChatRepository`, `ConversationsNotifier`, `ChatMessagesNotifier`, `ConversationsScreen` (search, mute/archive/delete, online dot, typing preview, unread count), `ChatScreen` (real-time messages, typing indicator, delivery/read ticks, media/file upload, reply, edit, delete, reactions, shared post cards), `NewChatScreen`, `SharePostSheet`

---

## Prerequisites

- **Node.js** `>= 20` & **npm** `>= 10`
- **PostgreSQL** `>= 15` (or **Docker** with `docker compose`)
- **Flutter SDK** `>= 3.22` & **Dart SDK** `>= 3.4`

---

## 1. Backend Setup (`social_media_backend`)

### Install Dependencies
```bash
cd social_media_backend
npm install
```

### Environment & Media Storage Configuration
```bash
cp .env.example .env
```
Configure PostgreSQL (`DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME`) and JWT secrets (`JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`).

Media storage (`MEDIA_STORAGE_PROVIDER`):
- `local` (default for local dev): saves validated uploads to `MEDIA_LOCAL_DIR` (`uploads`) and serves them at `/uploads/*` via `MEDIA_PUBLIC_BASE_URL` (e.g. `http://localhost:3000/uploads`).
- `s3`: uses AWS S3 / S3-compatible bucket (`S3_BUCKET`, `S3_REGION`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_PUBLIC_BASE_URL`, optional `S3_ENDPOINT`), enabling `POST /api/v1/media/presign`.
- `cloudinary`: uses `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET`.

### Database Migrations
Start PostgreSQL (optional Docker):
```bash
docker compose up -d
```
Apply all migrations (`InitialSetup`, `CreateAuthUsersProfiles`, `CreateSocialMediaCore`, `CreateChatModule`):
```bash
npm run migration:run
```

### Run Backend & Verify
```bash
npm run start:dev
```
- Health endpoint: `GET http://localhost:3000/api/v1/health`
- Swagger UI: `http://localhost:3000/api/docs`
- Socket.IO endpoint: `ws://localhost:3000` (JWT passed via `auth: { token }`)

```bash
npm run build
npm run lint
npm test
npm run test:e2e
```

---

## 2. Frontend Setup (`social_media_frontend`)

### Initialize Platform Runners (First-Time Local Setup)
```bash
cd social_media_frontend
flutter create . --project-name social_media_frontend
flutter pub get
```

### Run the App
- **iOS Simulator / macOS / Desktop**:
  ```bash
  flutter run --dart-define=API_BASE_URL=http://localhost:3000/api/v1
  ```
- **Android Emulator** (`10.0.2.2` maps to host `localhost`):
  ```bash
  flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api/v1
  ```

### Run Flutter Analysis & Tests
```bash
flutter analyze
flutter test
```

---

## 3. API & WebSocket Endpoints Summary

### Social Media REST (`/api/v1/*`)
- **Media**: `POST /media/upload`, `POST /media/presign`, `DELETE /media/:id`
- **Posts**: `POST /posts`, `GET /posts/:id`, `PATCH /posts/:id`, `DELETE /posts/:id`, `GET /users/:id/posts`
- **Feed**: `GET /feed?cursor=&limit=15`
- **Likes**: `POST /posts/:id/like`, `DELETE /posts/:id/like`, `GET /posts/:id/likes`
- **Comments**: `POST /posts/:id/comments`, `GET /posts/:id/comments`, `PATCH /comments/:id`, `DELETE /comments/:id`, `POST /comments/:id/replies`
- **Follows**: `POST /users/:id/follow`, `DELETE /users/:id/follow`, `GET /users/:id/followers`, `GET /users/:id/following`, `GET /users/me/follow-requests`, `POST /users/me/follow-requests/:id/accept`, `POST /users/me/follow-requests/:id/reject`
- **Bookmarks**: `POST /posts/:id/bookmark`, `DELETE /posts/:id/bookmark`, `GET /users/me/bookmarks`
- **Notifications**: `GET /notifications`, `GET /notifications/unread-count`, `PATCH /notifications/:id/read`, `PATCH /notifications/read-all`

### Chat & Messaging REST (`/api/v1/chat/*`)
- `POST /chat/conversations/direct` — Start or retrieve 1-to-1 direct conversation
- `GET /chat/conversations?page=&limit=&search=&archived=` — Paginated & searchable conversation list
- `GET /chat/conversations/:id` — Conversation details (membership enforced)
- `PATCH /chat/conversations/:id/preferences` — Mute / archive / soft-delete conversation for self
- `GET /chat/unread-count` — Total unread message count across non-archived conversations
- `GET /chat/conversations/:id/messages?cursor=&limit=&search=` — Cursor-paginated history & message search
- `POST /chat/conversations/:id/messages` — Send message (`TEXT`, `IMAGE`, `VIDEO`, `FILE`, `POST_SHARE`)
- `POST /chat/conversations/:id/read` — Mark messages read and emit read receipts
- `PATCH /chat/messages/:id` — Sender-only edit
- `DELETE /chat/messages/:id` — Sender-only soft-delete
- `POST /chat/messages/:id/reactions` / `DELETE /chat/messages/:id/reactions` — Add/remove emoji reactions
- `POST /chat/attachments/upload` & `GET /chat/attachments/:id` — Validated attachment upload & authorized retrieval

### Socket.IO Events
- **Server -> Client**: `connection:ready`, `user:online`, `user:offline`, `message:new`, `message:updated`, `message:deleted`, `message:delivered`, `message:read`, `message:reaction:updated`, `typing:start`, `typing:stop`, `error`
- **Client -> Server (with acks)**: `conversation:join`, `conversation:leave`, `message:send`, `message:edit`, `message:delete`, `message:delivered`, `message:read`, `typing:start`, `typing:stop`, `message:reaction:add`, `message:reaction:remove`

---

## 4. End-to-End Manual Testing Steps
1. Register two accounts (`user_a` and `user_b`) on two devices/emulators.
2. On `user_a`, open **Profile -> Edit Profile**, enable **Private Account**, and save; share posts on **Create**.
3. On `user_b`, search for `user_a` in **Explore**, follow them (and have `user_a` accept), then tap **Message** on `user_a`'s profile to start a direct chat.
4. Exchange real-time text, photo/video, and file attachments; verify live **Online** dot, **typing...**, checkmarks (`SENT` -> `DELIVERED` -> `READ`), replies, edits, soft-deletes, and emoji reactions.
5. Tap **Send** (Share-to-Chat) on a `PostCard` from `user_a`'s feed, send to `user_b`, and tap the shared post card inside `ChatScreen` to open `PostDetailScreen`.
6. Background or leave the chat on `user_b`, send another message from `user_a`, verify the unread **Chat** badge and `NEW_MESSAGE` notification in **Activity** (tapping opens the thread).
