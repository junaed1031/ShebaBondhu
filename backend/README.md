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
- **`scripts/get_test_token.py`**: CLI helper to retrieve a Firebase Auth ID token using email and password via `accounts:signInWithPassword`.
