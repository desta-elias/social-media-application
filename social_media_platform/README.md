# Social Media Platform (Phases 1–3)

A modular, production-oriented Social Media platform built as two completely independent repositories under `social_media_platform/`:

1. **`social_media_frontend/`** — Flutter & Dart mobile client (Riverpod, GoRouter `StatefulShellRoute`, Dio with single-flight refresh, `flutter_secure_storage`, `cached_network_image`, `image_picker`, `video_player`, light/dark Material 3 design system).
2. **`social_media_backend/`** — NestJS & TypeScript modular monolith backend (PostgreSQL, TypeORM with migrations, Argon2id, JWT + refresh token rotation, Swagger, Helmet, rate limiting, versioned `/api/v1/` endpoints).

Both projects preserve clean boundaries for future **Chat module** integration (`users.id` UUID permanent shared identity, shared JWT auth, centralized `AppRoutes` + reserved `/chat` destination, and extensible `notifications`).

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
- `notifications/` — In-app notifications (`GET /notifications`, `GET /notifications/unread-count`, `PATCH /notifications/:id/read`, `PATCH /notifications/read-all`)

### Frontend Structure (`social_media_frontend/lib/`)
- `core/` — `AppConfig` (with `resolveMediaUrl`), `Dio` + `AuthInterceptor`, `TokenStorageService`, `AppRoutes` + `GoRouter` (`StatefulShellRoute.indexedStack`), `MainScaffold` (5-tab bottom navigation), Material 3 light/dark `AppTheme`
- `features/authentication/` — Login, Register, `AuthNotifier` session restoration
- `features/feed/` — `HomeFeedScreen` (cursor infinite scroll, pull-to-refresh, optimistic like/bookmark), `ExploreScreen` (real user search + discovery grid)
- `features/posts/` — `CreatePostScreen` (multi-image/video picker, progress bar, cancel upload, visibility/comments toggles), `PostDetailScreen`, `PostCard`, `PostMediaGallery` (image carousel + `VideoPlayer`)
- `features/comments/` — `CommentsSection` (comments, nested replies, edit/delete)
- `features/follows/` — `FollowRequestsScreen` (accept/reject), `FollowListScreen` (followers/following)
- `features/bookmarks/` — `BookmarksScreen` (private saved posts)
- `features/notifications/` — `NotificationsScreen` + unread badge counter
- `features/profiles/` — `ProfileScreen` (Follow/Requested/Following button, private account lock, posts list), `EditProfileScreen` (includes Private Account toggle)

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
Apply all migrations (`InitialSetup`, `CreateAuthUsersProfiles`, `CreateSocialMediaCore`):
```bash
npm run migration:run
```

### Run Backend & Verify
```bash
npm run start:dev
```
- Health endpoint: `GET http://localhost:3000/api/v1/health`
- Swagger UI: `http://localhost:3000/api/docs`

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

## 3. Phase 3 API Endpoints Summary

- **Media**: `POST /api/v1/media/upload`, `POST /api/v1/media/presign`, `DELETE /api/v1/media/:id`
- **Posts**: `POST /api/v1/posts`, `GET /api/v1/posts/:id`, `PATCH /api/v1/posts/:id`, `DELETE /api/v1/posts/:id`, `GET /api/v1/users/:id/posts`
- **Feed**: `GET /api/v1/feed?cursor=&limit=15`
- **Likes**: `POST /api/v1/posts/:id/like`, `DELETE /api/v1/posts/:id/like`, `GET /api/v1/posts/:id/likes`
- **Comments**: `POST /api/v1/posts/:id/comments`, `GET /api/v1/posts/:id/comments`, `PATCH /api/v1/comments/:id`, `DELETE /api/v1/comments/:id`, `POST /api/v1/comments/:id/replies`
- **Follows**: `POST /api/v1/users/:id/follow`, `DELETE /api/v1/users/:id/follow`, `GET /api/v1/users/:id/followers`, `GET /api/v1/users/:id/following`, `GET /api/v1/users/me/follow-requests`, `POST /api/v1/users/me/follow-requests/:id/accept`, `POST /api/v1/users/me/follow-requests/:id/reject`
- **Bookmarks**: `POST /api/v1/posts/:id/bookmark`, `DELETE /api/v1/posts/:id/bookmark`, `GET /api/v1/users/me/bookmarks`
- **Notifications**: `GET /api/v1/notifications`, `GET /api/v1/notifications/unread-count`, `PATCH /api/v1/notifications/:id/read`, `PATCH /api/v1/notifications/read-all`

---

## 4. End-to-End Manual Testing Steps
1. Register two accounts (`user_a` and `user_b`) on the mobile client.
2. On `user_a`, open **Profile -> Edit Profile**, enable **Private Account**, and save.
3. On `user_a`, open the **Create** tab, add caption + photo(s)/video, publish, and verify it appears in **Home** feed.
4. On `user_b`, use **Explore** to search for `user_a`, open their profile, verify posts are locked (`403`), and tap **Follow** (shows `Requested`).
5. On `user_a`, open **Activity** (or **Follow Requests**), accept `user_b`'s request.
6. On `user_b`, refresh `user_a`'s profile and **Home** feed: posts are now visible. Like, comment, reply, and bookmark a post.
7. Verify `user_b`'s **Saved Posts** shows the bookmarked post, while `user_a`'s **Saved Posts** does not.
8. Verify `user_a`'s **Activity** tab shows notifications and **Mark all read** clears the unread badge.
