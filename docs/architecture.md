# ShebaBondhu: Architecture

Version 1.0 | 22 October 2026

---

## 1. System Overview

```
┌─────────────────────────────────────────────────────────────────────┐
│                          FLUTTER APP                                │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐  │
│  │  Home    │ │ Sheba AI │ │ Medicine │ │  Doctor  │ │  Family  │  │
│  └────┬─────┘ └────┬─────┘ └────┬─────┘ └────┬─────┘ └────┬─────┘  │
│       │            │            │            │            │          │
│  ┌────┴────────────┴────────────┴────────────┴────────────┴────┐    │
│  │              Dio HTTP Client + Auth Interceptor              │    │
│  │         (attaches Firebase ID token to every request)        │    │
│  └──────────────────────────┬───────────────────────────────────┘    │
│                             │                                        │
│  ┌──────────────────────────┴───────────────────────────────────┐    │
│  │        Firebase Auth SDK (email/Google sign-in only)          │    │
│  └──────────────────────────────────────────────────────────────┘    │
│  ┌──────────────────────────────────────────────────────────────┐    │
│  │  Local Notifications (flutter_local_notifications)           │    │
│  └──────────────────────────────────────────────────────────────┘    │
│  ┌──────────────────────────────────────────────────────────────┐    │
│  │  Speech-to-Text (device speech recognition, Bangla/English)  │    │
│  └──────────────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────────────┘
                              │  HTTPS
                              ▼
┌─────────────────────────────────────────────────────────────────────┐
│                    FASTAPI BACKEND (Docker)                          │
│                                                                     │
│  ┌────────────────────────────────────────────────────────────────┐  │
│  │                   Middleware Layer                              │  │
│  │  • Firebase ID Token verification                              │  │
│  │  • Role-based access control                                   │  │
│  │  • Request logging & correlation ID                            │  │
│  │  • Rate limiting (per-user)                                    │  │
│  │  • CORS                                                        │  │
│  └──────────────────────────┬─────────────────────────────────────┘  │
│                             │                                        │
│  ┌──────────────────────────┴─────────────────────────────────────┐  │
│  │                   Router / API Layer                            │  │
│  │  auth │ profile │ medicine │ reading │ doctor │ appointment │   │  │
│  │  guardian │ chat │ notification │ admin │ cron                  │  │
│  └──────────────────────────┬─────────────────────────────────────┘  │
│                             │                                        │
│  ┌──────────────────────────┴─────────────────────────────────────┐  │
│  │                   Service Layer                                 │  │
│  │  AuthService │ ProfileService │ MedicineService │               │  │
│  │  ReadingService │ DoctorService │ AppointmentService │          │  │
│  │  GuardianService │ ChatService │ NotificationService │          │  │
│  │  AgentOrchestrator │ AdminService │ CronService                │  │
│  └──────────────────────────┬─────────────────────────────────────┘  │
│                             │                                        │
│  ┌──────────────────────────┴─────────────────────────────────────┐  │
│  │                   Agent Layer                                   │  │
│  │  Runtime (Tool Calling + Confirmation) → Tool Registry          │  │
│  │  • Safety Rules (RED)   • Medicine & Health Tracking Tools      │  │
│  │  • Guardian Alert Hook  • Doctor / Family / Records (future)    │  │
│  │  ┌──────────────┐                                               │  │
│  │  │ LLM Wrapper  │ (provider-agnostic: Gemini / Claude / GPT)   │  │
│  │  └──────────────┘                                               │  │
│  └──────────────────────────┬─────────────────────────────────────┘  │
│                             │                                        │
│  ┌──────────────────────────┴─────────────────────────────────────┐  │
│  │                 Repository Layer                                │  │
│  │  UserRepo │ MedicineRepo │ ReadingRepo │ DoctorRepo │          │  │
│  │  AppointmentRepo │ GuardianRepo │ ChatRepo │ AlertRepo │       │  │
│  │  NotificationRepo                                               │  │
│  │  ─────────────────────────────────────────────                  │  │
│  │  All Firestore access is encapsulated here.                     │  │
│  │  Swap to Postgres by replacing only this layer.                 │  │
│  └──────────────────────────┬─────────────────────────────────────┘  │
│                             │                                        │
└─────────────────────────────┼───────────────────────────────────────┘
                              │
              ┌───────────────┼───────────────┐
              ▼               ▼               ▼
      ┌──────────────┐ ┌──────────┐  ┌───────────────┐
      │  Firestore   │ │ FCM      │  │ Gemini Flash  │
      │  (Spark)     │ │ (push)   │  │ (LLM API)     │
      └──────────────┘ └──────────┘  └───────────────┘
```

External trigger:
```
  cron-job.org ──(POST /internal/cron/missed-doses)──▶ FastAPI
```

---

## 2. Backend Layering (Modular Monolith)

### 2.1 Layers (top → bottom)

| Layer | Responsibility | Rules |
|-------|---------------|-------|
| **Middleware** | Auth verification, RBAC, rate limiting, CORS, logging | No business logic. Every request gets a correlation ID. |
| **Router / API** | HTTP endpoint definitions, request validation (Pydantic), response serialization | Thin. Calls service layer. Never touches Firestore directly. |
| **Service** | Business logic, validation, authorization, side-effect hooks, orchestration between repos and agents | May call multiple repos in a single operation. Raises domain exceptions. Reused directly by Agent tool executors. |
| **Agent** | Single tool-calling runtime (`google-genai` function calling with a tool group + policy), deterministic RED safety rules, deterministic yes/no confirmation check, and shared Tool Registry | Agents are an LLM + tool group + policy, not separate services. Tools call the same Service functions as REST endpoints. Accesses LLM Wrapper for AI calls. |
| **Repository** | Firestore CRUD, query building, denormalization writes | Only layer that imports `google-cloud-firestore`. One repo class per collection family. |
| **LLM Wrapper** | Provider-agnostic interface for language model calls | Abstracts model selection, prompt formatting, token limits, retries, caching. |

### 2.2 Dependency direction

```
Router → Service → Agent → LLM Wrapper
                 ↘        ↗
                  Repository
```

- Routers depend on Services, never on Repos.
- Services depend on Repos and may invoke the Agent runtime.
- Agent tool executors call the **same** Service functions used by REST routers (sharing validation, authorization, and hooks like reading triage and dose rules); read/safety helpers may also read via Repos and call LLM Wrapper.
- Repos depend only on the Firestore SDK.
- No circular dependencies. No layer skipping.

### 2.3 Module boundaries

Each domain module (auth, medicine, doctor, etc.) has its own:
- `router.py` — endpoint definitions
- `service.py` — business logic
- `schemas.py` — Pydantic request/response models
- `repository.py` — Firestore access
- `exceptions.py` — domain-specific errors

Shared code lives in `core/` (auth, config, middleware, base classes).

---

## 3. Flutter App Structure

### 3.1 Architecture pattern: Feature-first + Riverpod

```
lib/
├── core/              # Shared utilities, theme, routing, DI
│   ├── config/        # Environment config, API base URL
│   ├── theme/         # Colors, typography, Bangla font setup
│   ├── routing/       # GoRouter setup, route guards
│   ├── network/       # Dio client, auth interceptor, error handler
│   ├── l10n/          # Bangla/English localization
│   └── utils/         # Date formatting, validators, etc.
├── features/
│   ├── auth/          # Login, registration, onboarding
│   ├── home/          # Patient dashboard
│   ├── chat/          # Sheba AI chat + voice input
│   ├── medicine/      # Medicine list, schedule, adherence
│   ├── reading/       # Sugar/BP manual entry + trends
│   ├── doctor/        # Doctor search, profiles, appointments
│   ├── family/        # Guardian connection, invite codes
│   ├── profile/       # Health profile editing
│   ├── guardian_home/ # Guardian dashboard
│   ├── doctor_home/   # Doctor view (requests, prescriptions)
│   └── emergency/     # SOS screen, hospital list, 999
├── shared/
│   ├── widgets/       # Reusable UI components
│   ├── models/        # Shared data models
│   └── providers/     # Shared Riverpod providers (auth state, user)
└── main.dart
```

### 3.2 Key Flutter packages

| Package | Purpose |
|---------|---------|
| `firebase_auth` | Email/Google sign-in |
| `firebase_messaging` | Receive push notifications |
| `flutter_local_notifications` | Medicine reminders (offline) |
| `speech_to_text` | Bangla/English voice input |
| `dio` | HTTP client to FastAPI |
| `flutter_riverpod` | State management + DI |
| `go_router` | Declarative routing with auth guards |
| `geolocator` | GPS for emergency/hospital distance |
| `url_launcher` | wa.me links, 999 call, Google Maps |
| `flutter_localizations` + `intl` | Bangla/English i18n |
| `fl_chart` | Reading trend charts |

### 3.3 State management approach

- **Riverpod** for all state. No StatefulWidgets for business logic.
- `authStateProvider` → watches Firebase Auth state, triggers route guards.
- Feature-level providers: `medicineListProvider`, `chatMessagesProvider`, etc.
- API calls via `AsyncNotifier` pattern (loading / data / error states).
- Optimistic UI updates where safe (e.g., marking a dose taken).

---

## 4. Request Flow (Happy Path)

```
Flutter App                    FastAPI Backend                    Firestore
    │                               │                               │
    │  1. User action               │                               │
    │  (e.g., mark dose taken)      │                               │
    │                               │                               │
    │  2. Dio interceptor attaches  │                               │
    │     Firebase ID token         │                               │
    │──── POST /medicines/doses ───▶│                               │
    │     { dose_log_id, taken_at? }│                               │
    │                               │  3. Middleware verifies token  │
    │                               │     with Firebase Admin SDK   │
    │                               │     → extracts uid + role     │
    │                               │                               │
    │                               │  4. Router validates body     │
    │                               │     (Pydantic)                │
    │                               │                               │
    │                               │  5. Service: MedicineService  │
    │                               │     .record_dose()            │
    │                               │     (early/future/same-day    │
    │                               │      checks, time-based late) │
    │                               │                               │
    │                               │  6. Repo: atomic transaction  │
    │                               │─────updates dose_log &──────▶│
    │                               │     daily_summaries/{today}   │
    │                               │                               │
    │                               │  7. Service: post-transaction │
    │                               │     GuardianAlertAgent hook   │
    │                               │     (dose_confirmed / late)   │
    │                               │                               │
    │◀── 200 { dose_log } ─────────│                               │
    │                               │                               │
    │  8. UI updates optimistically │                               │
```

---

## 5. Authentication Flow

### 5.1 Sign-in (client-side)

```
┌────────────────────────────────────────────────┐
│                  Flutter App                    │
│                                                 │
│  1. User taps "Sign in with Google" or enters   │
│     email/password                              │
│                                                 │
│  2. firebase_auth SDK → Firebase Auth servers   │
│     → returns UserCredential                    │
│                                                 │
│  3. App calls user.getIdToken()                 │
│     → JWT with uid, email, provider             │
│                                                 │
│  4. App stores token in memory (Riverpod)       │
│     Dio interceptor attaches:                   │
│     Authorization: Bearer <idToken>             │
│                                                 │
│  5. App calls POST /auth/register or            │
│     GET /me to create/fetch profile              │
└────────────────────────────────────────────────┘
```

### 5.2 Token verification (server-side, every request)

The backend has two auth dependencies:

```python
# Pseudocode — dependencies

async def get_firebase_user(request):
    """Verifies Firebase ID token only. Returns decoded token.
    Used by /auth/register and GET /me (where no user doc may exist yet)."""
    token = request.headers["Authorization"].split("Bearer ")[1]
    decoded = firebase_admin.auth.verify_id_token(token)
    # decoded contains: uid, email, sign_in_provider
    return decoded  # No user doc lookup

async def get_current_user(request):
    """Verifies token AND loads user doc. Returns full user object.
    Used by all endpoints that require an existing user."""
    decoded = await get_firebase_user(request)
    user_doc = await user_repo.get_by_uid(decoded["uid"])
    if not user_doc:
        raise 404  # NOT_REGISTERED
    return user_doc  # uid, role, etc.
```

### 5.3 Role-based access

```python
# Dependency injection for role checking
def require_role(*allowed_roles):
    def checker(user = Depends(get_current_user)):
        if user.role not in allowed_roles:
            raise 403
        return user
    return checker

# Usage in a router
@router.get("/guardian/patients")
async def list_patients(user = Depends(require_role("guardian"))):
    ...
```

### 5.4 Token refresh

- Firebase ID tokens expire after 1 hour.
- The Dio interceptor catches 401 responses, calls `user.getIdToken(forceRefresh: true)`, and retries the request once.
- If refresh fails → redirect to login screen.

---

## 6. Agent Runtime & Orchestration Flow (Slice 4.4)

### 6.1 Core model

Agents are **an LLM with a tool group and a policy**, not separate microservices or separate agent classes. Each user chat message (including transcribed voice messages) triggers **at most one LLM call**.

```
User message (text or voice STT)
       │
       ▼
  1. Triage safety rules (RED)        ──match──▶ Immediate RED emergency pipeline
       │ (no match)                              (no confirmation wait, no LLM needed)
       ▼
  2. Deterministic yes/no check       ──match──▶ Confirm or cancel active pending_action
       │ (only if pending_action                 (no LLM call)
       │  exists; else treat as new msg)
       ▼
  3. Deterministic read answers       ──match──▶ Direct schedule / interaction response
       │ (Slice 4.3 fast path)                   (no LLM call)
       ▼
  4. Single LLM tool-calling call     ──▶ FunctionCallingConfigMode.ANY (required call)
       │                                  AutomaticFunctionCallingConfig(disable=True)
       ├── reply(severity, reason_code, text)  ──▶ Ordinary answer (replaces JSON schema)
       ├── read tool(s) (max 3 calls)          ──▶ Execute via Service → deterministic format
       └── write tool(s) (≤5 same-tool calls)  ──▶ Validate → stage pending_action card (+ optional reply)
```

### 6.2 Chat message pipeline

1. User sends a message via `POST /chat/messages` (or voice STT output auto-sent to the same endpoint).
2. `ChatService` persists the user message in `chat_sessions/{session_id}/messages`.
3. **Step 1 — RED safety rules first (Slice 4.2, unchanged):** Deterministic `RED_RULES` run before any confirmation check or LLM call. A RED symptom or reading in the message never waits for a pending action confirmation: it immediately triggers `GuardianAlertAgent` (if `notify_guardian` is true), marks `daily_summaries/{today}.has_emergency = true`, and returns `severity: "red"` with `show_emergency_actions: true`.
4. **Step 2 — Deterministic yes/no confirmation check:** Only when an active, unexpired `pending` action exists in `users/{uid}/pending_actions` for this `session_id`, the runtime checks the normalized message against curated word lists in `backend/app/agents/confirmation_words.json` (marked `REVIEW`):
   - **Yes words** (`bn`, `en`, `banglish` — e.g., `হ্যাঁ`, `ঠিক আছে`, `করো`, `yes`, `ok`, `haan`, `thik ache`, ...) → execute the pending action immediately via `POST /chat/actions/{id}/confirm` logic (no LLM call) and store the result message in the session.
   - **No words** (e.g., `না`, `বাদ দাও`, `cancel`, `no`, `na`, ...) → cancel the pending action (no LLM call) and store the cancellation message in the session.
   - **Anything else** → treat as a new message and continue to Step 3.
5. **Step 3 — Deterministic read answers (Slice 4.3):** Before calling the LLM, the orchestrator's `medicine_read_fast_path` hook checks `backend/app/agents/medicine_intents.json` (marked `REVIEW`). After triage normalization (Unicode NFC, lower-case, Bangla-to-ASCII digits, punctuation stripped), it matches strict whole phrases in `bn`, `en`, and `banglish` for `schedule_today`, `next_dose`, `dose_status` (did I take X), `medicine_list`, and the fixed interaction phrase `"Check a medicine / ওষুধ মিলিয়ে দেখুন"`. Bare words (e.g., `"ওষুধ"`) never trigger an intent, and any message containing a symptom keyword (from `triage_rules.json` plus `medicine_intents.json`) skips the fast path. Matching reads answer directly via `medicine_reads.py` templates (or the interaction engine) with zero LLM call, do not increment the daily 50-message quota, work even when the LLM is unavailable or unconfigured, and return `agent: "medicine"` and `suggested_action: "open_medicine_tab"`. Non-matching or ambiguous messages return no match and continue to Step 4.
6. **Step 4 — Single LLM tool-calling call:**
   - Uses `google-genai` function calling with `FunctionCallingConfig(mode=FunctionCallingConfigMode.ANY)` so the model is **required** to emit a function call, and `AutomaticFunctionCallingConfig(disable=True)` so the backend executes tools itself.
   - One declared function is `reply(severity, reason_code, text)` for ordinary conversational or triage answers (green/yellow/red), replacing the `response_mime_type="application/json"` + `response_schema` approach from Slice 4.2.
   - All other declared functions are action tools from the Tool Registry filtered by the caller's role.
   - Tool call limits per LLM response: up to **3 read tool calls**, or up to **5 write tool calls of the same tool** grouped into **ONE** `pending_actions/{id}` document (an accompanying `reply` call may provide text shown above the card). If the model mixes different write tools in one response, only the group of the **first** write tool is kept and the user is asked to do the rest in a separate message; any write calls beyond 5 are ignored with a note that only the first 5 were used.
   - Read tools execute immediately through the Service layer and their result is formatted deterministically into the assistant reply (preserving the **one LLM call per user message** invariant).
   - Write tools **never** execute directly: the backend validates all args with the tool's Pydantic model, builds the localized confirmation card (`bn` / `en`), cancels any older `pending` action in the same session, and stores a `pending_actions/{id}` document (10-minute expiry).
   - Unknown tool names or invalid tool arguments are rejected and turned into a friendly clarifying question in the user's language rather than failing or guessing.
7. `ChatService` persists the assistant message (and returns optional `pending_action` card metadata) to Flutter.

### 6.3 Tool Registry & Confirmation Lifecycle

Every tool registered in `backend/app/agents/registry.py` declares:

```python
@dataclass(frozen=True)
class ToolDefinition:
    name: str
    description: str
    args_model: type[BaseModel]          # Same validation constraints as REST schemas
    kind: Literal["read", "write"]
    allowed_roles: tuple[str, ...]       # e.g. ("patient",)
    executor: Callable[..., Awaitable[ToolResult]]  # Calls REST Service functions
    summariser: Callable[[BaseModel, str], ConfirmationCard] | None  # bn / en card
```

- **Shared service execution:** Every `executor` calls the **same** Service functions used by the REST API (`MedicineService`, `ReadingService`, etc.), inheriting all REST validation, role/ownership checks, transactions, and side-effect hooks (such as `raise_reading_event` on `record_reading` and early/late/undo rules on dose tools).
- **One pending action per session:** Creating a new pending action atomically cancels any existing `pending` action in that `session_id`.
- **Multi-item batching:** A single user message may propose up to **5 items** (e.g., adding multiple medicines from one message) staged as **one** `pending_actions/{id}` document.
- **Confirmation & expiry:** Pending actions expire after **10 minutes** (`expires_at`). Users confirm or cancel either by tapping the card's Confirm/Cancel button (`POST /chat/actions/{id}/confirm` or `POST /chat/actions/{id}/cancel`) or by replying with a yes/no word in chat.
- **Later slices:** Doctor tools (Phase 5), family/guardian tools (Phase 6), and records tools (Phase 2+) will register into this **same** Tool Registry without introducing separate agent services.

#### Medicine Agent v2 & Health Tracking Tools

| Tool | Kind | Role | Notes & Validation |
|------|------|------|--------------------|
| `get_today_doses` | `read` | `patient` | Reads today's schedule/status via `MedicineService` |
| `list_medicines` | `read` | `patient` | Lists active/all medicines via `MedicineService` |
| `check_interactions` | `read` | `patient` | Checks a medicine against active medicines using the shared verified-only interaction engine (`backend/app/agents/interactions.py` + `interactions.json`). LLM prompt forbids answering interaction questions from its own knowledge; every interaction answer appends the fixed safety disclaimer and never says a combination is safe |
| `get_latest_readings` | `read` | `patient` | Fetches recent sugar/BP readings via `ReadingService` |
| `add_medicine` | `write` | `patient` | Requires medicine `name` and explicit `dose` strength (never invented by LLM); maps vague time words via `backend/app/agents/time_words.json` (`REVIEW`) labeled `"suggested time"` on card; runs shared verified-only drug interaction warnings on `add_medicine` |
| `update_medicine` | `write` | `patient` | Partial update validated like `PATCH /medicines/{id}`; includes card warning `"Change only if your doctor told you to"` (`bn`/`en`) whenever dose or schedule changes |
| `deactivate_medicine` | `write` | `patient` | Soft-delete (`is_active = false`) confirmation card |
| `record_reading` | `write` | `patient` | Validates sugar (`mg/dL` or `mmol/L`) and BP (`systolic > diastolic`) exactly like `POST /readings`; on confirm, runs `raise_reading_event` triage hook |
| `mark_dose_taken` | `write` | `patient` | Enforces same-day, `DOSE_EARLY_WINDOW_MINUTES`, and `FUTURE_TIME` rules via `MedicineService` |
| `undo_dose` | `write` | `patient` | Enforces today-only and `undo_count < 3` via `MedicineService` |

- **Vague time words (`backend/app/agents/time_words.json`, marked `REVIEW`):** `সকাল` → `08:00`, `দুপুর` → `13:00`, `বিকাল` → `17:00`, `রাত` → `21:00`. When any time is inferred from a vague word, the confirmation card explicitly marks it as `"suggested time"` (localized `bn`/`en`).
- **No invented dose strength:** If the user asks to add or change a medicine without stating a dose strength (e.g., `"500mg"`), the runtime rejects/withholds the write and asks a clarifying question instead of guessing.
- **Dose change safety note:** Any `update_medicine` confirmation card changing `dose`, `frequency`, or `times` carries the warning `"Change only if your doctor told you to"` (localized `bn`/`en`).
- **Verified interaction warnings & engine:** Both `check_interactions` (LLM read tool and fast-path fixed phrase) and `add_medicine` confirmation card warnings use the same engine in `backend/app/agents/interactions.py` backed by `backend/app/agents/interactions.json`. Only `verified == true` entries are used in production (in `APP_ENV=development` unverified entries may optionally be surfaced tagged `[UNVERIFIED]`). Every interaction answer ends with the fixed disclaimer (`this list is small and not complete, no warning does not mean it is safe, please ask your doctor or pharmacist`) and never claims a combination is safe. The LLM tool-calling system prompt explicitly instructs the model to always call `check_interactions` for interaction questions and never answer from its own knowledge.

#### Doctor & Appointment Tools

| Tool | Kind | Role | Notes & Validation |
|------|------|------|--------------------|
| `search_doctors` | `read` | `patient` | Searches approved active doctors via `DoctorService`; returns up to 5 cards and stores `last_doctor_ids` / `last_doctor_results` on the chat session |
| `suggest_doctors` | `read` | `patient` | Deterministic Doctor Match via `specialty_hints.json` (no confirmation, no LLM call inside tool); returns up to 5 approved doctor cards with plain localized `reason` values in `doctor_results` |
| `generate_doctor_summary` | `read` | `patient` | Changes no data (no confirmation, no PDF rendered server-side); returns `{ type: "open_summary_pdf", days, note }` in `action` plus a short bilingual text so the app can call `POST /pdf/doctor-summary` |
| `list_appointments` | `read` | `patient` | Lists the patient's own upcoming and recent appointments via `AppointmentService` (no confirmation card) |
| `request_appointment` | `write` | `patient` | Resolves doctor only from `last_doctor_results` of the last `search_doctors` call in the same session (ordinal or name match; asks if ambiguous or unknown); converts relative dates using today's `Asia/Dhaka` date/weekday injected into the system prompt; always sets `allow_summary = false` (card displays `"Health summary sharing: Off"`); executes via `AppointmentService.create_appointment` on confirm |

- **Yellow triage auto-suggestions:** When a chat response has `severity == "yellow"` and `suggest_doctor == true`, `ChatService` calls the deterministic Doctor Match service to attach up to 3 `doctor_suggestions` cards with plain reasons. Lookup errors (or timeouts) are swallowed and logged without health data so the chat request never fails.

### 6.4 LLM Wrapper interface

```python
class LLMProvider(ABC):
    @abstractmethod
    async def generate(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        max_output_tokens: int = 500,
        response_mime_type: str | None = None,
        response_schema: dict[str, Any] | None = None,
    ) -> LLMResponse:
        pass

    @abstractmethod
    async def generate_with_tools(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        tools: list[dict[str, Any]],
        mode: str = "ANY",
        max_output_tokens: int = 500,
    ) -> LLMToolResponse:
        """Uses FunctionCallingConfigMode.ANY and AutomaticFunctionCallingConfig(disable=True)."""
        pass

class GeminiProvider(LLMProvider):
    """Google Gemini implementation via google-genai (automatic function execution disabled)."""
    ...
```

### 6.5 Triage Agent safety rules & Voice input

Before any confirmation check or LLM call, a deterministic rule engine (`backend/app/agents/triage_rules.json`) checks for emergencies:

```python
RED_RULES = [
    # (pattern, condition)
    ("sugar > 400 or sugar < 50", "Dangerously abnormal glucose"),
    ("bp_systolic > 180 or bp_diastolic > 120", "Hypertensive crisis"),
    ("keywords: chest pain, breathing difficulty, unconscious, seizure", "Acute emergency"),
    ("sugar > 300 AND symptoms: dizzy/vomiting/blurred vision", "DKA risk"),
]
# If any rule matches → RED immediately, no LLM needed, never waits for confirmation
# If no rule matches → LLM tool-calling classifies via reply(severity, reason_code, text) or proposes a tool call
```

**Voice input:** Speech-to-text transcripts from Flutter go through the exact same `POST /chat/messages` pipeline. Voice messages may be auto-sent without an extra send tap because all write operations still require explicit confirmation via the confirmation card or a follow-up yes/no confirmation.

### 6.6 Security & Prompt-Injection Controls

- **`user_id` is never an LLM argument:** The authenticated `uid` and `role` come solely from Firebase Auth middleware and are injected server-side into tool executors.
- **Strict argument & tool validation:** Unknown tool names and invalid Pydantic arguments are rejected and converted into a friendly clarifying question.
- **Tool call cap:** Up to **3 read tool calls** per LLM response, or up to **5 write tool calls of the same tool** grouped into **ONE** pending action (max 5 items; mixed write tools keep only the first group and ask the user to send the rest separately).
- **Prompt injection cannot write state:** Even if untrusted text tricks the LLM into emitting a write tool call, writes never execute automatically—the user sees the exact validated fields and warnings on the confirmation card and must confirm explicitly.
- **Privacy:** Request bodies, chat transcripts, and health data are never written to application logs.

---

## 7. Missed-Dose Cron Job Flow

```
┌──────────────┐        ┌─────────────────────────┐        ┌───────────┐
│ cron-job.org │─POST──▶│ /internal/cron/          │        │ Firestore │
│ (every 10m)  │        │   missed-doses           │        │           │
└──────────────┘        │                          │        │           │
                        │ 1. Verify CRON_SECRET    │        │           │
                        │    header                │        │           │
                        │                          │        │           │
                        │ 2. Collection group query│──read─▶│           │
                        │    on dose_logs:         │        │           │
                        │    status == "pending"   │        │           │
                        │    AND scheduled_at      │        │           │
                        │    < now - GRACE_MINUTES │        │           │
                        │                          │        │           │
                        │ 3. For each missed dose: │        │           │
                        │    a. Mark as "missed"   │─write─▶│           │
                        │    b. Update daily       │─write─▶│           │
                        │       adherence summary  │        │           │
                        │    c. GuardianAlertAgent  │        │           │
                        │       .send_missed_dose  │        │           │
                        │       _alert(patient_id) │        │           │
                        │                          │        │           │
                        │ 4. Return { processed: N}│        │           │
                        └─────────────────────────┘        └───────────┘
                                     │
                                     ▼
                              ┌─────────────┐
                              │     FCM      │
                              │ (push to     │
                              │  guardian)   │
                              └─────────────┘
```

### Security for the cron endpoint

- **Not** behind Firebase Auth (no user token).
- Protected by a shared secret in the `X-Cron-Secret` header.
- The secret is set as an environment variable on both cron-job.org and the backend.
- The endpoint returns 403 if the secret doesn't match.
- Rate-limited to prevent abuse even if the secret leaks.

### Timing

- Cron runs every **10 minutes**.
- A dose is considered missed if `scheduled_time + MISSED_GRACE_MINUTES < now` and `status == "pending"`.
- `MISSED_GRACE_MINUTES` is an environment variable (default: 30). The grace period prevents false alerts when a user is just a few minutes late.
- `DOSE_EARLY_WINDOW_MINUTES` is an environment variable (default: 60) controlling how early before `scheduled_at` (clamped to the dose's `Asia/Dhaka` day) a patient can mark a dose as taken.
- `PRE_ALERT_MINUTES` is an environment variable (default: 10). Before marking missed doses, the cron nudges the patient via FCM (`dose_prealert`) for pending doses within the grace window where `scheduled_at < now - (MISSED_GRACE_MINUTES - PRE_ALERT_MINUTES)` and `prealert_sent_at` is unset (skipped if `MISSED_GRACE_MINUTES < 2 * PRE_ALERT_MINUTES`).
- When the cron sends a `missed_dose` alert, it records `missed_alert_sent_at` on those doses and never sends a second missed alert for a dose that already has `missed_alert_sent_at` (including after a patient undoes a taken dose). All status transitions append to `status_history` (capped at 10 entries).
- The cron uses a collection-group query on `dose_logs` (not a per-user query), so cost scales with the number of overdue doses, not the number of users.

---

## 8. Notification Flow

### 8.1 Channel architecture (interface-based)

```python
class NotificationChannel(ABC):
    @abstractmethod
    async def send(self, recipient_id: str, message: NotificationMessage) -> bool:
        pass

class FCMChannel(NotificationChannel):
    """Push notification via Firebase Cloud Messaging. MVP default."""
    async def send(self, recipient_id: str, message: NotificationMessage) -> bool:
        # Look up FCM token for recipient
        # Send via firebase_admin.messaging
        ...

class WhatsAppChannel(NotificationChannel):
    """WhatsApp Business API. Phase 2 channel."""
    async def send(self, recipient_id: str, message: NotificationMessage) -> bool:
        raise NotImplementedError("WhatsApp channel: needs Business account + card")

class NotificationService:
    def __init__(self, channels: list[NotificationChannel]):
        self.channels = channels  # MVP: [FCMChannel]

    async def notify(self, recipient_id: str, message: NotificationMessage):
        for channel in self.channels:
            try:
                await channel.send(recipient_id, message)
            except Exception as e:
                logger.error(f"Channel {channel.__class__.__name__} failed: {e}")
                # Continue to next channel
```

### 8.2 Notification types

| Type | Trigger | Recipient | Channel (MVP) |
|------|---------|-----------|---------------|
| Medicine reminder | Scheduled time | Patient | Local notification (phone) |
| Missed dose follow-up | Scheduled + 15 min | Patient | Local notification |
| Dose pre-alert | Cron job (within grace window, `PRE_ALERT_MINUTES` before missed) | Patient | FCM push (generic, no medicine names) |
| Missed dose alert | Cron job (30 min past) | Guardian | FCM push |
| Dose confirmed | Patient records on-time dose after missed alert | Guardian | FCM push (generic, no medicine names) |
| Dose taken late | Patient takes dose after grace window | Guardian | FCM push (generic, no medicine names) |
| Emergency (RED) | Triage agent | Guardian | FCM push |
| Yellow triage | Triage agent | Guardian | FCM push (summary only) |
| Appointment request | Patient action | Doctor | FCM push (generic, no names or reasons, recipient language) |
| Appointment confirmed / rejected | Doctor action | Patient | FCM push (generic, no names or reasons, recipient language) |
| Appointment cancelled | Patient or doctor action | Other side | FCM push (generic, no names or reasons, recipient language) |
| Guardian invite | Patient action | Guardian | FCM push |
| Prescription sent | Doctor action | Patient | FCM push (generic, no medicine names, recipient language) |
| Prescription confirmed / declined | Patient action | Doctor | FCM push (generic, no medicine names, recipient language) |

### 8.3 Medicine reminders (local, on-device)

- When a user adds/updates a medicine schedule, the Flutter app schedules local notifications via `flutter_local_notifications`.
- These work **offline** — no server involved.
- The schedule is synced from the backend on each medicine list fetch.
- A "Taken" action button on the notification calls `POST /medicines/doses` when tapped.

### 8.4 Guardian alert content (privacy rules)

For a RED (emergency) alert, the guardian receives **only**:

```json
{
  "type": "emergency",
  "title": "Emergency Alert",
  "body": "Rahela needs urgent help.",
  "data": {
    "patient_name": "Rahela Begum",
    "emergency_notice": "Very high sugar detected with symptoms",
    "latest_reading": { "type": "sugar", "value": 320, "unit": "mg/dL" },
    "location": { "lat": 23.8103, "lng": 90.4125 }
  }
}
```

Guardians **never** receive chat content, AI conversation details, or full medical history.

---

## 9. Error Handling Strategy

### 9.1 Backend error hierarchy

```python
class ShebaBondhuError(Exception):
    """Base exception for all app errors."""
    status_code: int = 500
    error_code: str = "INTERNAL_ERROR"
    message: str = "An unexpected error occurred"

class AuthenticationError(ShebaBondhuError):
    status_code = 401
    error_code = "AUTH_ERROR"

class AuthorizationError(ShebaBondhuError):
    status_code = 403
    error_code = "FORBIDDEN"

class NotFoundError(ShebaBondhuError):
    status_code = 404
    error_code = "NOT_FOUND"

class ValidationError(ShebaBondhuError):
    status_code = 422
    error_code = "VALIDATION_ERROR"

class ConflictError(ShebaBondhuError):
    status_code = 409
    error_code = "CONFLICT"  # e.g. ACTION_EXPIRED, ACTION_ALREADY_DONE

class RateLimitError(ShebaBondhuError):
    status_code = 429
    error_code = "RATE_LIMITED"

class LLMError(ShebaBondhuError):
    status_code = 503
    error_code = "LLM_UNAVAILABLE"
```

### 9.2 Standardized error response

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Medicine name is required",
    "details": { "field": "name" },
    "request_id": "abc-123-def"
  }
}
```

### 9.3 Flutter error handling

- Dio interceptor catches HTTP errors and maps to typed exceptions.
- Riverpod `AsyncNotifier` exposes `AsyncValue` (loading / data / error).
- UI shows user-friendly error messages (in Bangla/English based on locale).
- Network errors → "No internet connection. Please try again."
- 503 (LLM down) → "AI assistant is temporarily unavailable. Please try again later."
- Retry with exponential backoff for transient failures (5xx, network).

### 9.4 LLM error fallback

- If the LLM call fails, the Triage Agent falls back to rule-based-only classification.
- If rules can't classify → respond with: "I couldn't process that right now. If you feel unwell, please contact a doctor or call 999."
- Never silently swallow an LLM failure during a health conversation.

---

## 10. Configuration and Environment Handling

### 10.1 Backend configuration

All config via environment variables (12-factor app). No secrets in code.

```
# .env.example (never committed)

# Firebase
FIREBASE_PROJECT_ID=shebabondhu-dev
GOOGLE_APPLICATION_CREDENTIALS=/app/firebase-service-account.json

# LLM
LLM_PROVIDER=gemini           # gemini | claude | openai
LLM_API_KEY=<key>
LLM_MODEL=                    # required, no default — must match provider's current model list
LLM_MAX_TOKENS_PER_REQUEST=500
LLM_DAILY_LIMIT_PER_USER=50   # rate limit

# Cron security
CRON_SECRET=<random-secret>

# Dose tracking
MISSED_GRACE_MINUTES=30       # minutes after scheduled time before a dose is marked missed / late
DOSE_EARLY_WINDOW_MINUTES=60  # minutes before scheduled time a dose can be marked taken
PRE_ALERT_MINUTES=10          # minutes before missed cutoff to nudge patient via FCM

# App
APP_ENV=development            # development | staging | production
LOG_LEVEL=INFO
CORS_ORIGINS=http://localhost:3000,http://localhost:8080

# Sentry
SENTRY_DSN=<optional>
```

### 10.2 Flutter configuration

```dart
// Environments via --dart-define
// flutter run --dart-define=API_BASE_URL=http://localhost:8000
class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000',
  );
}
```

### 10.3 Docker

```dockerfile
FROM python:3.12-slim
# Install WeasyPrint dependencies (pango, cairo, etc.)
# Install Noto Sans Bengali font
COPY requirements.txt .
RUN pip install -r requirements.txt
COPY ./app /app
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

Render deploys directly from the Docker image.

---

## 11. Security and Privacy Measures

### 11.1 Data in transit

- All client-to-backend traffic over HTTPS (TLS 1.2+).
- Render provides free TLS certificates.
- Firebase Auth SDK uses HTTPS internally.
- HSTS headers enabled.

### 11.2 Data at rest

- Firestore encrypts data at rest by default (Google-managed keys).
- No health data is stored on the client device beyond the Firebase Auth token and cached UI state.
- Chat history is fetched from the server, not persisted locally.

### 11.3 Access control

| Layer | Mechanism |
|-------|-----------|
| Firestore | Security rules deny ALL client reads/writes. Only the service account (backend) can access. |
| API endpoints | Firebase ID token verified on every request. Role checked via dependency injection. |
| Guardian data | Patient must explicitly accept the guardian connection. Patient can revoke at any time. Guardian endpoints filter data to permitted fields only. |
| Doctor data | Patient must grant permission before the doctor can view the summary PDF. |
| Admin endpoints | Restricted to users with `role: "admin"`. Admin role is set manually in Firestore (not self-assignable). |

### 11.4 Firestore security rules (deny all client access)

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Deny all client access. Only the backend service account writes.
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

### 11.5 Health data privacy

- **Minimal data collection:** Only health data necessary for the app's function is collected.
- **Consent required:** The registration flow includes a mandatory consent screen.
- **Guardian visibility is limited:** Guardians see medicine status, readings, alerts, and reports — never AI chat content.
- **Emergency override:** In a RED alert, the guardian receives the emergency notice, patient's location, and latest reading — regardless of other sharing settings.
- **LLM data handling:**
  - Development: Only fake/synthetic data sent to LLM free tier.
  - Production (when card available): Paid tier with data processing agreements.
  - Prompts include instructions not to store or learn from the conversation.
  - No patient-identifiable data in LLM prompts — use anonymized context.
- **No analytics on health data** without explicit opt-in consent.
- **Audit trail:** All data access is logged with user ID, action, and timestamp (via request logging middleware).

### 11.6 Rate limiting

- Per-user rate limits on all endpoints (configurable via env vars).
- Stricter limits on LLM-consuming endpoints (chat): e.g., 50 messages/user/day.
- Cron endpoint rate-limited to 10 calls/minute (prevents abuse).
- 429 responses include `Retry-After` header.

### 11.7 Input validation

- All inputs validated via Pydantic models with strict types and constraints.
- Chat messages sanitized before LLM prompt injection.
- Medicine names and readings validated against reasonable ranges.
- File uploads restricted (Phase 2) to specific types and sizes.

---

## 12. Assumptions Made

| # | Assumption | Impact if wrong |
|---|-----------|-----------------|
| 1 | Gemini Flash free tier is sufficient for development with fake data | May need to switch to another free-tier model |
| 2 | 10-minute cron interval is acceptable granularity for missed-dose checks | Could increase to 5 min if users want faster alerts |
| 3 | 30-minute grace period before a dose is "missed" | Configurable per medicine if needed later |
| 4 | Firestore Spark (50K reads/day, 20K writes/day) is enough for the pilot | Monitor closely; see firestore-schema.md for estimates |
| 5 | Render free tier is acceptable for development (15-min sleep) | Cold starts may frustrate during demos |
| 6 | Device speech recognition quality for Bangla is acceptable | May need to add a cloud STT fallback later |
| 7 | The admin panel is a separate minimal web app (not part of the Flutter app) | Could be a Flutter web build if preferred |
