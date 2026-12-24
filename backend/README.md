# ShebaBondhu Backend

FastAPI modular monolith backend for the ShebaBondhu digital health assistant for elderly patients in Bangladesh.

## Prerequisites

- Python 3.12+
- Firebase service account credentials JSON (for production or non-mocked local Firestore access)

## Environment Setup

1. Copy `.env.example` to `.env`:
   ```bash
   cp .env.example .env
   ```
2. Populate the environment variables in `.env`:
   - `FIREBASE_PROJECT_ID`: Your Firebase project ID
   - `GOOGLE_APPLICATION_CREDENTIALS`: Path to your `serviceAccountKey.json`
   - `FIREBASE_WEB_API_KEY`: Firebase Web API key (from Firebase Console > Project Settings > General)
   - `APP_ENV`: `development` | `staging` | `production`
   - `CRON_SECRET`: Secret token for protecting internal cron tasks
   - `MISSED_GRACE_MINUTES`: Minutes after scheduled time before a dose is marked missed (default: `30`)
   - `DOSE_EARLY_WINDOW_MINUTES`: Minutes before scheduled time a dose can be marked taken (default: `60`)
   - `EMERGENCY_ALERT_COOLDOWN_MINUTES`: Cooldown minutes between emergency pushes for the same patient (default: `10`)
   - `LLM_PROVIDER`: LLM provider name (e.g., `gemini`). Required for `/chat/*`
   - `LLM_API_KEY`: API key for the configured LLM provider. Required for `/chat/*`
   - `LLM_MODEL`: Model name (no default; must be set explicitly in `.env`). Required for `/chat/*`
   - `LLM_MAX_TOKENS_PER_REQUEST`: Max output tokens per chat reply (default: `500`)
   - `LLM_DAILY_LIMIT_PER_USER`: Daily per-user chat message limit in `Asia/Dhaka` date (default: `50`)

> **Important:** Never commit `.env` or `serviceAccountKey.json` to version control. Both are ignored in `.gitignore`.

## Installation

Create and activate a virtual environment, then install pinned dependencies:

### Windows (PowerShell):
```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

### Linux / macOS:
```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## Running the Server

Start the development server with hot-reload enabled:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Once running:
- **API Base URL:** `http://localhost:8000`
- **Health Check:** `http://localhost:8000/health`
- **Interactive Swagger Docs:** `http://localhost:8000/docs`
- **ReDoc:** `http://localhost:8000/redoc`

## Running Tests

Run the test suite with `pytest`:

```bash
pytest
```

Run with verbose output:

```bash
pytest -v
```

## Swagger UI & Test Token Authorization

The OpenAPI schema defines a Bearer authentication security scheme (`HTTPBearer(auto_error=False)`), enabling the **Authorize** button in Swagger UI (`http://localhost:8000/docs`). Protected endpoints display a lock icon, while public endpoints (such as `GET /health`) do not.

To obtain an ID token and authenticate in Swagger UI:

1. Ensure `FIREBASE_WEB_API_KEY` is configured in `backend/.env`.
2. Run the token generation script:
   ```bash
   python scripts/get_test_token.py <email> <password>
   ```
   Or omit arguments to be prompted:
   ```bash
   python scripts/get_test_token.py
   ```
   The script calls Firebase Auth REST API (`accounts:signInWithPassword`) and prints only the raw ID token to `stdout`.
3. In Swagger UI (`http://localhost:8000/docs`), click **Authorize** at the top right.
4. Paste the ID token into the `Value` field and click **Authorize**.
5. All protected endpoints will now include the Bearer token with requests.

## Deploying to Render

The backend is packaged as a Docker container using `python:3.12-slim` and is pre-configured to deploy seamlessly on Render Web Services.

### 1. Prerequisites
- A Render account ([render.com](https://render.com)).
- The ShebaBondhu Git repository pushed to GitHub or GitLab.
- Your Firebase service account credentials JSON (`serviceAccountKey.json`).

### 2. Create the Web Service on Render
1. Log in to the [Render Dashboard](https://dashboard.render.com).
2. Click **New +** and select **Web Service**.
3. Connect your Git repository.
4. Configure the service parameters:
   - **Name:** `shebabondhu-backend` (or your chosen service name)
   - **Region:** Nearest to your target audience (e.g., Singapore)
   - **Branch:** `main` (or active development branch)
   - **Root Directory:** `backend` *(Crucial: sets build context to backend/ where Dockerfile resides)*
   - **Runtime:** `Docker`
   - **Instance Type:** `Free` (or `Starter` $7/month for continuous uptime)

### 3. Add Firebase Service Account as a Secret File
Firebase credentials must never be committed to git. Use Render's Secret Files feature to mount the credentials inside the container:
1. In the Web Service configuration, expand **Advanced**.
2. Click **Add Secret File**.
3. Set **Filename** to:
   ```
   serviceAccountKey.json
   ```
4. In the **Contents** field, paste the full JSON contents of your local `serviceAccountKey.json`.
5. Render mounts this file inside the container at `/etc/secrets/serviceAccountKey.json`.

### 4. Configure Required Environment Variables
Under the **Environment Variables** section, add the following variables:

| Variable | Description | Example / Recommended Value |
|---|---|---|
| `FIREBASE_PROJECT_ID` | Your Firebase Project ID | `shebabondhu-dev` |
| `GOOGLE_APPLICATION_CREDENTIALS` | Path to the secret file mounted by Render | `/etc/secrets/serviceAccountKey.json` |
| `FIREBASE_WEB_API_KEY` | Firebase Web API key for Auth operations | `AIzaSy...` (from Firebase Console > Project Settings) |
| `APP_ENV` | Application environment mode | `production` (or `staging`) |
| `CRON_SECRET` | Secure random string for cron protection | *A strong random alphanumeric string* |
| `MISSED_GRACE_MINUTES` | Minutes after scheduled time before marking dose missed | `30` |
| `DOSE_EARLY_WINDOW_MINUTES` | Minutes before scheduled time a dose can be marked taken | `60` |
| `EMERGENCY_ALERT_COOLDOWN_MINUTES` | Cooldown minutes between emergency pushes for the same patient | `10` |
| `LLM_PROVIDER` | LLM provider identifier | `gemini` |
| `LLM_API_KEY` | Provider API key for Sheba AI chat | *Your Gemini API key* |
| `LLM_MODEL` | Model name (required, no default) | e.g. `gemini-2.5-flash` |
| `LLM_MAX_TOKENS_PER_REQUEST` | Max output tokens per reply | `500` |
| `LLM_DAILY_LIMIT_PER_USER` | Daily chat message cap per patient | `50` |

> **Note on `PORT`:** Render automatically injects the `PORT` environment variable (typically `10000`) into the running container. The `Dockerfile` reads `${PORT:-8000}` and instructs `uvicorn` to bind to `0.0.0.0` on that port. You do not need to manually configure `PORT` unless overriding.

### 5. Deploy & Verify
1. Click **Create Web Service**.
2. Wait for the Docker build to complete and the service to report `Live`.
3. Verify the public health endpoint:
   ```bash
   curl https://<your-service>.onrender.com/health
   ```
   Expected response:
   ```json
   {
     "status": "ok",
     "version": "1.0.0",
     "firestore": "connected",
     "timestamp": "..."
   }
   ```
4. Access interactive API documentation at:
   - `https://<your-service>.onrender.com/docs`
   - `https://<your-service>.onrender.com/redoc`

### 6. Connect Flutter Client
To point the Flutter mobile application to your deployed backend, run or build with `--dart-define`:
```bash
flutter run --dart-define=API_BASE_URL=https://<your-service>.onrender.com
```

### 7. Free Tier Notes
- On Render's Free tier, the web service spins down after 15 minutes of inactivity.
- The first request after spinning down (cold start) may take 50–60 seconds to respond while the container wakes up. Subsequent requests respond instantly.

## Deploying Firestore Indexes

Composite and collection-group indexes for all backend queries are defined in `firestore.indexes.json` at the repo root and wired via `firebase.json` (which intentionally configures **only** `firestore.indexes`).

### Audit & Verify Locally

From `backend/`:
```bash
python scripts/check_indexes.py
pytest tests/test_firestore_indexes.py
```

### Deploy via Firebase CLI

From the **repo root** (`ShebaBondhu/`):
```bash
firebase use <YOUR_FIREBASE_PROJECT_ID>
firebase deploy --only firestore:indexes
```

> **WARNING — Do NOT deploy Firestore rules from test-mode templates!**
> `firebase.json` intentionally omits `firestore.rules`. Never run `firebase init firestore` and overwrite/deploy rules with a test-mode template (`allow read, write: if true;`), and never run `firebase deploy` without `--only firestore:indexes`. All Firestore access in ShebaBondhu is backend-only via the Firebase Admin service account, and client reads/writes must remain denied.

## Implemented Architecture (Slice 0.1 & 0.2 Core)

- **`app/main.py`**: FastAPI application entry point with request-logging middleware injecting `request_id` into every request header (`X-Request-ID`), request state, and every log line via a structured logging filter.
- **`app/core/config.py`**: Pydantic `BaseSettings` reading environment variables (`FIREBASE_PROJECT_ID`, `GOOGLE_APPLICATION_CREDENTIALS`, `FIREBASE_WEB_API_KEY`, `APP_ENV`, `CRON_SECRET`).
- **`app/core/firebase.py`**: Firebase Admin SDK singleton initializer and Firestore client provider.
- **`app/core/errors.py`**: Standardized domain exception hierarchy (`ShebaBondhuError`, `AuthenticationError`, `AuthorizationError`, `NotFoundError`, `NotRegisteredError`, `ValidationError`, `RateLimitError`, `LLMError`) with global FastAPI error handlers returning the unified error envelope.
- **`app/core/security.py`**:
  - `bearer_scheme`: `HTTPBearer(auto_error=False)` declaring OpenAPI bearer security scheme.
  - `get_firebase_user`: Verifies Bearer ID token; raises `401 AUTH_REQUIRED` if credentials are missing or `401 AUTH_ERROR` if invalid/expired.
  - `get_current_user`: Depends on `get_firebase_user` and loads user doc from Firestore; raises `404 NOT_REGISTERED` if unregistered.
  - `require_role(*roles)`: Depends on `get_current_user` and returns `403 FORBIDDEN` if the caller lacks the required role.
  - `UserRepository`: Repository for fetching user records by UID.
- **`app/modules/health/router.py`**: Public `GET /health` endpoint reporting system status, version, Firestore connectivity, and timestamp (no auth required).
- **`app/modules/chat/` & `app/agents/`**: Patient-only Sheba AI chat (`POST /chat/messages`, `GET /chat/sessions`, `GET /chat/sessions/{session_id}/messages`), basic `AgentOrchestrator`, provider-agnostic `LLMProvider` (`google-genai` `GeminiProvider`), and daily usage counters at `users/{uid}/usage/{date}` (`Asia/Dhaka`).
- **`scripts/get_test_token.py`**: CLI helper to retrieve a Firebase Auth ID token using email and password via `accounts:signInWithPassword`.
- **`scripts/eval_prompts.py`**: Runs test prompts from `scripts/bangla_prompts.txt` through the configured `LLMProvider` with the Bangla system prompt and writes `scripts/eval_output.md` (gitignored, never reads real user data).

## Evaluating Bangla Chat Prompts

1. Ensure `LLM_PROVIDER`, `LLM_API_KEY`, and `LLM_MODEL` are set in `backend/.env`.
2. Add or edit test prompts (one per line) in `backend/scripts/bangla_prompts.txt`.
3. Run from `backend/`:
   ```bash
   python scripts/eval_prompts.py
   ```
4. Review the generated prompt/answer pairs in `backend/scripts/eval_output.md`.

## Bangla PDF Rendering Test (WeasyPrint)

`scripts/pdf_bangla_test.py` renders a one-page A4 proof-of-concept PDF (`scripts/test_bangla.pdf`, gitignored) using WeasyPrint (`70.0`) and bundled fonts in `app/pdf/fonts/`:
- `NotoSansBengali-Regular.ttf`
- `NotoSansBengali-Bold.ttf`
- `NotoSans-Regular.ttf`
- `NotoSans-Bold.ttf`

### Running on Windows (MSYS2)

WeasyPrint requires native Pango/HarfBuzz/GLib DLLs on Windows:

1. Install [MSYS2](https://www.msys2.org/) (default path: `C:\msys64`).
2. Open the **MSYS2 UCRT64** terminal from the Start menu and install Pango:
   ```bash
   pacman -S mingw-w64-ucrt-x86_64-pango
   ```
3. In **PowerShell** (inside `backend/` with `.venv` activated), set `WEASYPRINT_DLL_DIRECTORIES` and verify:
   ```powershell
   $env:WEASYPRINT_DLL_DIRECTORIES="C:\msys64\ucrt64\bin"
   weasyprint --info
   ```
   In **Command Prompt (`cmd.exe`)**:
   ```cmd
   set WEASYPRINT_DLL_DIRECTORIES=C:\msys64\ucrt64\bin
   weasyprint --info
   ```
4. Generate the test PDF:
   ```powershell
   python scripts/pdf_bangla_test.py
   ```
   Output is written to `backend/scripts/test_bangla.pdf` (gitignored).
5. Run the PDF pytest check (runs when MSYS2/Pango is available, skips automatically otherwise):
   ```powershell
   pytest -v tests/test_pdf_bangla.py
   ```

### Running in Docker (Linux / Render image)

Build the image from `backend/`:
```bash
docker build -t shebabondhu-backend .
```

Run the test script inside the container with a bind mount so `scripts/test_bangla.pdf` is written back to your host machine:

- **PowerShell:**
  ```powershell
  docker run --rm -v "${PWD}/scripts:/app/scripts" shebabondhu-backend python scripts/pdf_bangla_test.py
  ```
- **Bash / Linux / macOS:**
  ```bash
  docker run --rm -v "$(pwd)/scripts:/app/scripts" shebabondhu-backend python scripts/pdf_bangla_test.py
  ```

Open `backend/scripts/test_bangla.pdf` and visually verify conjuncts (`ক্ষ`, `স্ত্রী`, `জ্ঞান`, `দ্ব`, `ন্ত`, `শ্রী`, `বিদ্যালয়`), mixed Bangla/English text, bold heading, digits, table borders, and `8:05 AM` on a single A4 page.
