# ShebaBondhu: Build Plan

Version 1.0 | 22 October 2026

---

## Approach

Each **slice** is a vertical feature: backend endpoints + Firestore documents + Flutter screens + tests. Every slice produces a working, testable increment. Effort is calibrated for a **solo developer** working part-time (~3–4 hours/day).

**Effort key:**
- 🟢 S = 1–2 days
- 🟡 M = 3–5 days
- 🔴 L = 6–10 days

---

## Phase 0: Project Setup

### Slice 0.1 — Monorepo scaffold

**Effort:** 🟢 S (1 day)

**What to build:**
- Create the monorepo structure as per `repo-structure.md`
- Initialize `backend/` with FastAPI + Docker + `requirements.txt`
- Initialize `mobile/` with Flutter (`flutter create`)
- Setup `.gitignore`, `README.md`
- Create Firebase project, download config files
- Set up Firestore emulator for local development
- Create `docker-compose.yml` for backend + emulator
- Deploy "Hello World" FastAPI to Render free tier

**Acceptance criteria:**
- [ ] `docker compose up` starts the backend and Firestore emulator
- [ ] `GET /health` returns `{ "status": "ok" }` locally
- [ ] Flutter app runs on Android emulator
- [ ] Render deployment succeeds (free tier)
- [ ] Firebase project created with Auth, Firestore, FCM enabled

**Tests:**
- Backend: `test_health_endpoint` returns 200

---

### Slice 0.2 — Core infrastructure

**Effort:** 🟡 M (3 days)

**What to build:**
- **Backend:**
  - Firebase Admin SDK initialization
  - Auth middleware (verify Firebase ID token)
  - RBAC dependency (`require_role`)
  - Exception hierarchy + global error handlers
  - Pydantic `Settings` class (config from env vars)
  - Request logging middleware with correlation IDs
  - Firestore client singleton
  - Base repository class
- **Flutter:**
  - Riverpod setup (`ProviderScope`)
  - Dio client with auth interceptor (attaches ID token, handles 401 refresh)
  - GoRouter setup with auth guard
  - App theme (colors, typography, Noto Sans Bengali font)
  - L10n setup with Bangla and English ARB files (a few sample strings)

**Acceptance criteria:**
- [ ] Unauthenticated requests return 401
- [ ] Invalid tokens return 401
- [ ] Requests with wrong role return 403
- [ ] Error responses follow the standard envelope format
- [ ] Flutter app shows a placeholder screen with Bangla text correctly rendered
- [ ] Dio interceptor attaches token and handles refresh

**Tests:**
- Backend: `test_auth_middleware_rejects_no_token`, `test_auth_middleware_rejects_bad_token`, `test_rbac_rejects_wrong_role`
- Flutter: Widget test for theme rendering

---

## Phase 1: Walking Skeleton (Auth → Profile)

### Slice 1.1 — Registration + Profile fetch + FCM token

**Effort:** 🟡 M (4 days)

**What to build:**
- **Backend:**
  - `POST /auth/register` — create user doc in Firestore (accepted roles: `patient`, `guardian`, `doctor`; doctors start with `verification_status = "pending"`)
  - `GET /me` — return current user profile. Returns `404 NOT_REGISTERED` if no user doc exists (not 401).
  - `POST /me/consent` — record consent
  - `PUT /notifications/fcm-token` — register/update FCM device token
  - Two auth dependencies: `get_firebase_user` (token only, for `/auth/register` and `GET /me`) and `get_current_user` (token + user doc, for all other endpoints)
  - User repository (CRUD for `users` collection)
  - FCM token repository
- **Flutter:**
  - Login screen (email + Google sign-in via Firebase Auth)
  - Registration Step 1 screen (name, DOB, gender, role, language)
  - Consent screen
  - Auth state provider (watches Firebase Auth, redirects)
  - Post-login flow: call `GET /me`, if 404 → redirect to register
  - FCM token registration on app startup via `PUT /notifications/fcm-token`

**Acceptance criteria:**
- [ ] New user: Google sign-in → `GET /me` returns 404 → register screen → consent → home (placeholder)
- [ ] Returning user: Google sign-in → `GET /me` returns profile → home
- [ ] Email sign-up works
- [ ] User document appears in Firestore (or emulator)
- [ ] Role is stored correctly (patient, guardian, doctor)
- [ ] Doctor registration sets `verification_status = "pending"`
- [ ] `admin` role is rejected at registration
- [ ] Consent timestamp is recorded
- [ ] FCM token is stored on login

**Tests:**
- Backend: `test_register_creates_user`, `test_register_duplicate_409`, `test_register_rejects_admin_role`, `test_get_me_returns_profile`, `test_get_me_unregistered_404`, `test_fcm_token_update`
- Flutter: Widget test for login screen, integration test for sign-in flow

---

### Slice 1.2 — Profile completion (Step 2)

**Effort:** 🟢 S (2 days)

**What to build:**
- **Backend:**
  - `PATCH /me` — update profile fields
- **Flutter:**
  - Registration Step 2 screen (conditions, allergies, medicines, blood group, height, weight, emergency contact)
  - Profile view/edit screen
  - "Skip for now" option

**Acceptance criteria:**
- [ ] Patient can fill health profile after registration
- [ ] Profile can be edited later from Profile screen
- [ ] Guardian registration is shorter (no health fields)
- [ ] Doctor registration shows BMDC number + specialty fields

**Tests:**
- Backend: `test_update_profile`, `test_update_profile_validation`

---

## Phase 2: Medicine Core

### Slice 2.1 — Medicine CRUD + schedule

**Effort:** 🟡 M (4 days)

**What to build:**
- **Backend:**
  - `POST /medicines` — add medicine
  - `GET /medicines` — list medicines
  - `PATCH /medicines/{id}` — update
  - `DELETE /medicines/{id}` — deactivate
  - `POST /internal/cron/generate-doses` — create daily dose_logs with deterministic IDs (`{date}_{time}_{medicine_id}`)
  - Medicine and dose_log repositories
- **Flutter:**
  - Medicine list screen
  - Add medicine screen (name, dose, frequency, times)
  - Medicine detail/edit screen
  - Local notification scheduling (flutter_local_notifications)

**Acceptance criteria:**
- [ ] Patient adds a medicine with schedule
- [ ] Medicine appears in list with correct times
- [ ] Editing a medicine updates future doses
- [ ] Deactivating a medicine sets `is_active = false`
- [ ] Local notification fires at scheduled time
- [ ] Daily dose generation cron creates correct dose_logs with deterministic IDs
- [ ] Re-running the cron is idempotent (existing dose_logs not overwritten)

**Tests:**
- Backend: `test_add_medicine`, `test_list_medicines`, `test_generate_daily_doses`
- Flutter: Widget test for medicine list, add form

---

### Slice 2.2 — Dose tracking + adherence

**Effort:** 🟡 M (4 days)

**What to build:**
- **Backend:**
  - `GET /medicines/doses/today` — today's doses with status (lazy generation: creates dose_logs if they don't exist)
  - `POST /medicines/doses` — mark dose as taken (allows `pending|missed → taken`; adds `taken_late` boolean)
  - `GET /medicines/adherence` — weekly adherence from daily_summaries
  - Daily summary update logic (on dose taken, including missed→taken correction)
  - Adherence calculation: `adherence_pct` computed only over doses already due (taken + missed + overdue pending). If nothing is due yet, status is green.
  - Environment variable: `MISSED_GRACE_MINUTES` (default: 30)
- **Flutter:**
  - Home dashboard medicine card with "Taken" buttons
  - Today's dose list (pending/taken/missed status)
  - Weekly adherence chart (fl_chart)
  - Notification action button "Taken" → calls API

**Acceptance criteria:**
- [ ] Patient sees today's doses on home screen
- [ ] `GET /medicines/doses/today` lazily generates dose_logs if they don't exist
- [ ] Tapping "Taken" on a pending dose marks it taken and updates summary
- [ ] Tapping "Taken" on a missed dose transitions it to taken with `taken_late = true`, adjusts daily summary (missed-1, taken+1), and sends guardian a "dose taken" push
- [ ] Weekly adherence shows last 7 days with color coding
- [ ] Adherence percentage is calculated only over due doses
- [ ] Before any dose is due, adherence status is green

**Tests:**
- Backend: `test_record_dose`, `test_record_dose_from_missed`, `test_adherence_calculation_due_only`, `test_lazy_dose_generation`
- Flutter: Widget test for dose card, adherence chart

---

### Slice 2.3 — Missed-dose cron + guardian alert

**Effort:** 🟡 M (3 days)

> **Dependency:** Slice 6.1 (guardian connection) should be completed before this slice, so guardians can receive alerts.

**What to build:**
- **Backend:**
  - `POST /internal/cron/missed-doses` — detect and process missed doses using a collection-group query on `dose_logs` (`status == "pending" AND scheduled_at < now - MISSED_GRACE_MINUTES`)
  - Cron secret auth middleware
  - Guardian Alert Agent (MVP: sends FCM push)
  - FCM notification channel implementation
  - Alert repository (log all alerts)
  - Required Firestore index: collection-group composite on `dose_logs` (`status` ASC, `scheduled_at` ASC)
- **Setup:**
  - Register cron-job.org to call the endpoint every 10 minutes (POST, not GET)
- **Flutter:**
  - Receive and display FCM push notifications

**Acceptance criteria:**
- [ ] Dose not taken after MISSED_GRACE_MINUTES → marked "missed" by cron
- [ ] Guardian receives push notification for missed dose
- [ ] Cron endpoint rejects requests without valid secret
- [ ] Cron endpoint uses POST method
- [ ] Collection-group query works across all users' dose_logs
- [ ] Alert is logged in Firestore
- [ ] FCM push is received and displayed on guardian's device

**Tests:**
- Backend: `test_missed_dose_detection`, `test_cron_auth_rejects_bad_secret`, `test_guardian_alert_sent`, `test_collection_group_query`

---

## Phase 3: Health Readings

### Slice 3.1 — Sugar and BP entry + trends

**Effort:** 🟡 M (3 days)

**What to build:**
- **Backend:**
  - `POST /readings` — add sugar or BP reading
  - `GET /readings` — reading history with trend
  - Reading validation (reasonable ranges)
  - Daily summary update on new reading
  - If reading triggers safety rule → raise event (for future triage integration)
- **Flutter:**
  - Add reading screen (sugar or BP toggle)
  - Reading history with trend chart
  - Health snapshot card on home dashboard

**Acceptance criteria:**
- [ ] Patient enters sugar reading → stored and visible
- [ ] Patient enters BP reading (systolic + diastolic) → stored
- [ ] Out-of-range values are rejected with clear error
- [ ] Trend chart shows last 7–30 days
- [ ] Home dashboard shows latest reading
- [ ] Daily summary updates with latest reading

**Tests:**
- Backend: `test_add_sugar_reading`, `test_add_bp_reading`, `test_reading_validation`, `test_trend_calculation`

---

## Phase 4: Sheba AI Chat

### Slice 4.1 — Chat infrastructure + basic LLM

**Effort:** 🟡 M (5 days)

**What to build:**
- **Backend:**
  - `POST /chat/messages` — send message, get AI response
  - `GET /chat/sessions` — list sessions
  - `GET /chat/sessions/{id}/messages` — message history
  - Chat session and message repositories
  - LLM wrapper (provider-agnostic interface)
  - Gemini Flash provider implementation
  - Orchestrator agent (basic: route all to LLM with health system prompt)
  - Rate limiting (50 messages/user/day)
- **Flutter:**
  - Chat screen with message bubbles
  - Text input + send button
  - Session list
  - Loading state while LLM responds

**Acceptance criteria:**
- [ ] Patient sends message → receives AI response
- [ ] Chat history persists across app restarts
- [ ] Multiple sessions supported
- [ ] Response includes Bangla text correctly
- [ ] Rate limit enforced at 50/day
- [ ] LLM failure → graceful error message (not crash)

**Tests:**
- Backend: `test_send_message`, `test_chat_history`, `test_rate_limit`, `test_llm_wrapper_gemini`, `test_llm_fallback_on_error`

---

### Slice 4.2 — Triage Agent + safety rules

**Effort:** 🟡 M (5 days)

**What to build:**
- **Backend:**
  - Triage Agent with rule-based safety layer
  - Red/yellow/green classification
  - Integration with Orchestrator (symptom → Triage)
  - Emergency event handling → Guardian Alert Agent
  - Update chat response with severity metadata
- **Flutter:**
  - Severity banner on chat messages (green/yellow/red)
  - Red alert: emergency card with hospitals + 999
  - Yellow alert: doctor recommendation prompt
  - Voice input (speech_to_text for Bangla/English)

**Acceptance criteria:**
- [ ] "My sugar is 450 and I feel dizzy" → RED (rule-based, no LLM needed)
- [ ] "I have a mild headache" → GREEN (LLM classifies)
- [ ] "I've had chest pain for 2 hours" → RED (keyword rule)
- [ ] RED → emergency card shown + guardian push notification
- [ ] YELLOW → "Consider seeing a doctor" + doctor suggestion
- [ ] Voice input in Bangla → transcribed → sent as message
- [ ] LLM failure → rule-based fallback only

**Tests:**
- Backend: `test_red_rules_sugar_high`, `test_red_rules_keywords`, `test_llm_triage_green`, `test_emergency_triggers_guardian_alert`
- Flutter: Widget test for severity banner, emergency card

---

### Slice 4.3 — Medicine Agent integration (on top of Slice 4.4 runtime)

**Effort:** 🟢 S (2 days)

**What to build:**
- **Backend:**
  - Deterministic read fast-path hook (`backend/app/agents/medicine.py` + `medicine_intents.json` marked `REVIEW`): strict whole-phrase matching in `bn`, `en`, and `banglish` for `schedule_today`, `next_dose`, `dose_status`, `medicine_list`, and the fixed interaction phrase `"Check a medicine / ওষুধ মিলিয়ে দেখুন"` — zero LLM call, skips when symptom keywords are present, never triggers on bare words, does not increment daily quota, works when LLM is down/unconfigured, returns `agent: "medicine"` and `suggested_action: "open_medicine_tab"`
  - Medicine name matching (`medicine_reads.py`): `difflib` high-threshold matching with `bn`/`en`/`banglish` aliases; asks `"Did you mean <name>?"` when uncertain
  - Shared verified-only interaction engine (`backend/app/agents/interactions.py` + `interactions.json` with 3 `EXAMPLE_DO_NOT_USE` placeholder entries `verified: false`): used by `check_interactions` READ tool, fast-path fixed phrase, and `add_medicine` card warnings; always ends with the fixed disclaimer and never claims a combination is safe; LLM prompt instructs never to answer interaction questions from its own knowledge

**Acceptance criteria:**
- [ ] Strict fast-path phrases for today's schedule, next dose, named medicine status, medicine list, and fixed interaction check answer without calling the LLM or incrementing the daily counter (and work when LLM is down)
- [ ] Symptom messages skip fast path; RED rules still run before fast path; bare words and ambiguous messages continue to LLM
- [ ] Uncertain fuzzy medicine match asks `"Did you mean <name>?"`
- [ ] Interaction checks use only `verified == true` entries in production (and tag `[UNVERIFIED]` if dev-only unverified entries are enabled), always append the fixed disclaimer, and never say a combination is safe
- [ ] `check_interactions` is registered as a `read` tool and `add_medicine` card warnings call the exact same interaction engine

**Tests:**
- Backend: 22 tests in `tests/test_slice_4_3_medicine_agent.py` covering fast path, symptom/RED/bare-word guards, fuzzy matching, LLM-down/quota-free behavior, verified-only interaction engine, `check_interactions` tool, shared `add_medicine` card engine, and cross-user isolation

---

### Slice 4.4 — Agent runtime (tool calling + confirmation)

**Effort:** 🟡 M (4 days)

**What to build:**
- **Backend:**
  - Tool registry (`backend/app/agents/registry.py`): each tool defines `name`, `description`, Pydantic `args_model`, `kind` (`read` | `write`), `allowed_roles`, `executor` (calls the **same** service functions as REST endpoints — same validation, authorization, and hooks like reading triage and dose rules), and `summariser` (builds confirmation card in `bn` and `en`). Doctor (Phase 5), family (Phase 6), and records (Phase 2+) tools will register into this same registry in later slices.
  - Agent runtime (`backend/app/agents/runtime.py`): one LLM call per user message, preserving the pipeline order: RED triage rules first (never waits for confirmation) → deterministic yes/no confirmation check (only when a pending action exists, using `backend/app/agents/confirmation_words.json` marked `REVIEW`) → deterministic read answers (Slice 4.3) → single `google-genai` tool-calling call (`FunctionCallingConfigMode.ANY`, `AutomaticFunctionCallingConfig(disable=True)`, `reply(severity, reason_code, text)` replacing Slice 4.2's JSON-schema mode + action tools; up to 5 write calls of the same tool grouped into ONE pending action + optional `reply`, or up to 3 read calls; mixed write tools keep only the first group).
  - Pending action store (`users/{uid}/pending_actions/{id}`): write tools never execute directly; backend validates args and stages up to 5 items as ONE pending action (10-minute `expires_at`, 1 pending action per session — a new proposal cancels the old one). Unknown tools and invalid args turn into a friendly clarifying question; `user_id` is never an LLM argument.
  - Endpoints: `POST /chat/actions/{id}/confirm`, `POST /chat/actions/{id}/cancel` (`patient` only, own actions only, idempotent, `409 ACTION_EXPIRED` / `ACTION_ALREADY_DONE`), and optional `pending_action` in `POST /chat/messages` response; confirmed action stores its result message in the chat session.
  - Medicine Agent v2 & health tracking tools:
    - Write tools: `add_medicine`, `update_medicine`, `deactivate_medicine`, `record_reading`, `mark_dose_taken`, `undo_dose`.
    - Read tools: `get_today_doses`, `list_medicines`, `get_latest_readings`.
    - Vague time words (`সকাল` → `08:00`, `দুপুর` → `13:00`, `বিকাল` → `17:00`, `রাত` → `21:00`) in `backend/app/agents/time_words.json` marked `REVIEW`, shown on the confirmation card as `"suggested time"`.
    - Never invent a dose strength (ask a clarifying question if missing); include `"Change only if your doctor told you to"` on dose-change cards; show interaction warnings from verified entries only on `add_medicine`.
- **Flutter:**
  - Confirmation card widget (`action_confirmation_card.dart`) in chat displaying `title`, `fields`, `warnings`, and Confirm / Cancel buttons.
  - Voice auto-send support: speech-to-text transcripts go through `POST /chat/messages` and may be auto-sent because writes always require confirmation.

**Acceptance criteria:**
- [ ] Ordinary answers return via `reply(severity, reason_code, text)` in a single LLM call (with `AutomaticFunctionCallingConfig(disable=True)` and `FunctionCallingConfigMode.ANY`)
- [ ] Write tools never execute directly; they return a localized (`bn`/`en`) `pending_action` card (max 5 items per action, 10-min expiry)
- [ ] Proposing a new write action cancels any existing `pending` action in the same session
- [ ] User can confirm or cancel via card buttons (`POST /chat/actions/{id}/confirm`, `POST /chat/actions/{id}/cancel`) or deterministic yes/no words (`bn`/`en`/`banglish`) without an LLM call
- [ ] Repeat confirm/cancel is idempotent (`200`), expired actions return `409 ACTION_EXPIRED`, and mismatched terminal states return `409 ACTION_ALREADY_DONE`
- [ ] `record_reading` confirmation triggers the `raise_reading_event` RED triage hook; `mark_dose_taken` / `undo_dose` enforce REST dose rules
- [ ] RED symptom/reading in chat bypasses confirmation and triggers emergency pipeline immediately
- [ ] Vague time words map via `time_words.json` and appear on the card as `"suggested time"`
- [ ] Missing dose strength, unknown tools, and invalid args produce a friendly clarifying question (never invented values)
- [ ] `update_medicine` dose/schedule changes display `"Change only if your doctor told you to"`; `add_medicine` surfaces verified-only interaction warnings
- [ ] Prompt injection cannot modify data without explicit user confirmation on the card showing exact values
- [ ] Voice messages auto-send safely through the same pipeline

**Tests:**
- Backend: `test_tool_registry_rbac`, `test_runtime_requires_function_call`, `test_yes_no_confirmation_words`, `test_confirm_cancel_idempotency_and_409`, `test_pending_action_expiry_and_single_per_session`, `test_red_rule_bypasses_pending_confirmation`, `test_medicine_tools_v2_validation_and_warnings`, `test_reading_tool_triggers_triage_hook`, `test_prompt_injection_cannot_write`
- Flutter: Widget test for confirmation card and voice auto-send

---

## Phase 5: Doctor & Appointments

### Slice 5.1 — Doctor search + profiles

**Effort:** 🟡 M (3 days)

**What to build:**
- **Backend:**
  - `GET /doctors/search` — search by specialty + city/area
  - `GET /doctors/{id}` — doctor profile
  - `PATCH /doctors/me` — doctor updates own profile
- **Flutter:**
  - Doctor search screen (specialty dropdown + city/area filter)
  - Doctor profile card
  - Doctor profile edit (for doctor role)

**Acceptance criteria:**
- [ ] Search returns only verified doctors
- [ ] Filter by specialty works
- [ ] Filter by city/area works
- [ ] Doctor can update their chamber address and fee info

**Tests:**
- Backend: `test_doctor_search_by_specialty`, `test_doctor_search_excludes_unverified`, `test_doctor_profile_update`

---

### Slice 5.2 — Appointments + prescriptions

**Effort:** 🟡 M (4 days)

**What to build:**
- **Backend:**
  - Part 1 (appointments lifecycle):
    - `POST /appointments` — patient requests (approved doctor only, max 3 open, 1 open per patient-doctor pair)
    - `GET /appointments`, `GET /appointments/{id}` — role-aware list/detail (computed `expired`, strict doctor allowlist)
    - `POST /appointments/{id}/confirm`, `/reject`, `/cancel`, `/complete` — transactional state transitions with `status_history`
    - `PATCH /appointments/{id}/summary-permission` — patient toggles `allow_summary` while `requested` or `confirmed`
    - Generic localized FCM notifications for request, confirm, reject, and cancel
  - Part 2 (prescriptions & appointment agent tools):
    - `POST /appointments/{id}/prescriptions` — doctor creates text-only prescription (max 10 items, `doctor_note` max 500 chars) for own `confirmed` or `completed` appointment (`sent` status, generic push to patient)
    - `GET /prescriptions`, `GET /prescriptions/{id}` — role-aware list/detail; patient review includes doctor name, appointment date, items, `doctor_note`, verified-only interaction notes + fixed advice sentence, and fixed disclaimer
    - `POST /prescriptions/{id}/confirm` (with optional `selected_item_ids`, idempotent, calls `MedicineService.create_medicine`, skips normalized duplicates as `skipped_duplicate`) and `POST /prescriptions/{id}/decline` (generic push to doctor)
    - Chat agent tools in Tool Registry: `request_appointment` (`write`, resolves doctor from last `search_doctors` in session, `allow_summary = false`, `Asia/Dhaka` date/weekday in system prompt, calls `AppointmentService.create_appointment`) and `list_appointments` (`read`, own upcoming & recent)
- **Flutter:**
  - Appointment request screen (from doctor profile)
  - Appointment list screen
  - Doctor dashboard: incoming requests, confirm/cancel
  - Prescription review screen (patient confirms → medicines added)

**Acceptance criteria:**
- [ ] Patient requests appointment → doctor gets push notification
- [ ] Doctor confirms → patient notified + status updated
- [ ] Doctor uploads prescription → patient notified
- [ ] Patient confirms prescription → medicines added to their list + dose logs created
- [ ] Status transitions are enforced (no invalid changes)

**Tests:**
- Backend: `test_create_appointment`, `test_appointment_status_transitions`, `test_prescription_upload`, `test_prescription_confirm_adds_medicines`

---

### Slice 5.3 — Doctor Match Agent + PDF

**Effort:** 🟡 M (4 days)

**What to build:**
- **Backend:**
  - Part 1 (Doctor Summary PDF):
    - `POST /pdf/doctor-summary` — patient-only on-demand PDF (`language`: `bn|en`, `days`: `7|14|30` default `14`, optional `note` max 500 chars)
    - `GET /appointments/{id}/summary.pdf` — doctor-only on-demand PDF (approved active doctor, own `confirmed` appointment only — denied for `requested`, `rejected`, `cancelled`, `expired`, and `completed` — with `allow_summary == true`; immediate revocation, appointment `reason` printed as note, `language` defaults to doctor's language)
    - WeasyPrint HTML template with bundled Prompt 0 fonts (`Noto Sans Bengali` + `Noto Sans`, Regular & Bold); A4, ≤2 pages, English digits and 12-hour AM/PM times in both languages, no charts, prominent allergies, readings (limit 60) + trends from readings module with units, adherence from `daily_summaries`, recent triage alerts (limit 10: date, severity, plain reason label only — never chat message text, never `self_harm`, no guardian info/email/phone), fixed footer disclaimer, `"No data recorded"` when empty
    - Response headers: `Content-Type: application/pdf`, `Content-Disposition: attachment; filename="ShebaBondhu_Summary_<YYYY-MM-DD>.pdf"` (no patient name), `Cache-Control: no-store`; never stored on disk or cloud storage
    - Audit: `summary_access_logs` collection (`appointment_id`, `doctor_id`, `patient_id`, `at`); patient `GET /appointments/{id}` returns `summary_last_viewed_at` (doctors cannot read the log)
    - Protection: 10 PDFs/hour/user Firestore counter (`429 RATE_LIMITED`), thread pool + `asyncio.Semaphore(1)` + 20s timeout (`503 PDF_BUSY` / `PDF_FAILED`), logs only IDs and durations
  - Part 2 (Doctor Match Agent):
    - `backend/app/data/specialty_hints.json` (`REVIEW`) — deterministic mapping from triage `reason_code` and profile checklist `conditions` to canonical `specialties.json` IDs with plain bilingual reasons (fallback: `general_physician` / `medicine`)
    - `GET /doctors/suggestions` (patient only, **no LLM call**) — uses latest yellow/green triage `reason_code`, recorded `conditions`, and optional profile `city` to pick up to 2 specialty IDs and return up to 5 approved doctors (same public allowlist as search) with a `reason` per doctor, ordered by city match
    - Yellow chat responses with `suggest_doctor == true` attach up to 3 `doctor_suggestions` cards via the same service (swallow and log errors so chat never fails)
    - Agent tools in the Slice 4.4 registry: `suggest_doctors` (`read`, no confirmation, returns `doctor_results` with reasons) and `generate_doctor_summary(days?, note?)` (`read`, returns `{ type: "open_summary_pdf", days, note }` in `action` plus short bilingual text); updated tool-calling system prompt (never describe medical conditions or recommend treatments)
- **Flutter:**
  - Doctor suggestion cards (in chat after yellow triage)
  - "Generate Summary" button (chat tab + doctor tab)
  - PDF viewer / share

**Acceptance criteria:**
- [ ] After yellow triage → doctor suggestions shown in chat
- [ ] PDF generates correctly with Bangla text
- [ ] PDF includes all required sections (with no chat text, no `self_harm`, no guardian/email/phone data, no charts)
- [ ] Doctor can only view PDF for their own `confirmed` appointment when `allow_summary` is `true`
- [ ] PDF is not stored — generated fresh each time, with `Cache-Control: no-store`
- [ ] Each doctor download logs to `summary_access_logs` and patient sees `summary_last_viewed_at` on `GET /appointments/{id}`

**Tests:**
- Backend: `test_doctor_match_suggestions`, `test_pdf_generation`, `test_pdf_bangla_rendering`, `test_pdf_access_denied_without_permission`

---

## Phase 6: Guardian System

> **Note:** Any family/guardian chat tools added in Phase 6 (and future records tools) register into the Slice 4.4 Tool Registry.

### Slice 6.1 — Guardian connection flow

**Effort:** 🟡 M (4 days)

**What to build:**
- **Backend:**
  - `POST /guardian/invite-code` — generate code
  - `POST /guardian/connect` — guardian uses code
  - `PATCH /guardian/links/{id}` — patient accepts/declines
  - `DELETE /guardian/links/{id}` — patient revokes
  - `GET /guardian/my-guardians`, `GET /guardian/my-patients`
  - Invite code repository (with expiry)
  - Guardian link repository
- **Flutter:**
  - Family tab (patient): list guardians, invite button
  - Invite screen: show code, share button
  - Connect screen (guardian): enter code
  - Accept/decline notification handling
  - Revoke access button

**Acceptance criteria:**
- [ ] Patient generates invite code (valid 48 hours)
- [ ] Guardian enters code → request sent to patient
- [ ] Patient accepts → guardian sees patient in their list
- [ ] Patient revokes → guardian loses access immediately
- [ ] Expired/used codes are rejected
- [ ] Previous code is invalidated when a new one is generated

**Tests:**
- Backend: `test_generate_invite_code`, `test_connect_with_code`, `test_accept_guardian`, `test_revoke_guardian`, `test_expired_code_rejected`

---

### Slice 6.2 — Guardian dashboard

**Effort:** 🟡 M (3 days)

**What to build:**
- **Backend:**
  - `GET /guardian/patients/{id}/status` — patient status (today's summary)
  - `GET /guardian/patients/{id}/readings` — patient readings (trend)
  - `GET /guardian/alerts` — alert history
  - Privacy enforcement: guardian sees only permitted data
- **Flutter:**
  - Guardian dashboard screen (per patient)
  - Medicine status card (green/yellow/red)
  - Latest readings card with trend
  - Alert history list
  - WhatsApp call button (`url_launcher` → `wa.me/...`)
  - Doctor suggestion button (links to doctor search)

**Acceptance criteria:**
- [ ] Guardian sees patient's today adherence status
- [ ] Guardian sees latest sugar and BP readings
- [ ] Guardian sees alert history (missed doses, emergencies)
- [ ] Guardian can call patient via WhatsApp
- [ ] Guardian CANNOT see chat history
- [ ] Revoked guardian gets 403 on all patient endpoints

**Tests:**
- Backend: `test_guardian_sees_status`, `test_guardian_cannot_see_chats`, `test_revoked_guardian_403`

---

## Phase 7: Emergency & Admin

### Slice 7.1 — Emergency handling

**Effort:** 🟢 S (2 days)

**What to build:**
- **Backend:**
  - `GET /emergency/hospitals` — curated list sorted by distance
  - `POST /emergency/alert` — manual SOS button trigger
- **Flutter:**
  - SOS button on home dashboard (always visible)
  - Emergency screen: hospital list, 999 call button, guardian alert status
  - Curated hospital JSON asset (`hospitals_bd.json`)
  - Distance calculation using geolocator

**Acceptance criteria:**
- [ ] SOS button triggers guardian push with location + latest reading
- [ ] Hospital list shows nearest 5 hospitals with distance
- [ ] Tapping hospital opens Google Maps
- [ ] 999 call button opens phone dialer
- [ ] Works even if GPS is unavailable (shows all hospitals without sorting)

**Tests:**
- Backend: `test_hospitals_sorted_by_distance`, `test_manual_sos_alert`
- Flutter: Widget test for SOS button, emergency screen

---

### Slice 7.2 — Admin panel

**Effort:** 🟢 S (2 days)

**What to build:**
- **Backend:**
  - `GET /admin/doctors/pending` — list unverified doctors
  - `PATCH /admin/doctors/{id}/verify` — approve/reject
  - `GET /admin/users` — list users by role
- **Admin panel:**
  - Minimal HTML/CSS/JS page
  - Firebase Auth (admin email sign-in)
  - Table of pending doctors with approve/reject buttons
  - Basic user list

**Acceptance criteria:**
- [ ] Admin logs in via Firebase Auth
- [ ] Pending doctors are listed with BMDC number
- [ ] Approve → doctor becomes searchable
- [ ] Reject → doctor is notified, stays hidden from search
- [ ] Non-admin users get 403

**Tests:**
- Backend: `test_admin_list_pending`, `test_admin_approve_doctor`, `test_admin_reject_doctor`, `test_non_admin_403`

---

## Phase 8: Polish & Launch Prep

### Slice 8.1 — Notifications polish

**Effort:** 🟢 S (2 days)

**What to build:**
- `GET /notifications` — notification history
- `PATCH /notifications/{id}/read` — mark as read
- Notification badge count on app
- Deep linking from push notifications to relevant screen

> **Note:** `PUT /notifications/fcm-token` is implemented in Slice 1.1.

**Acceptance criteria:**
- [ ] FCM token updates on every app launch (already from 1.1)
- [ ] Notification history screen lists all past notifications
- [ ] Tapping a push notification opens the relevant screen
- [ ] Unread count badge on notification bell

---

### Slice 8.2 — Localization + UI polish

**Effort:** 🟡 M (3 days)

**What to build:**
- Complete all Bangla translations in ARB files
- Bangla date/time formatting throughout
- Responsive layouts for different screen sizes
- Loading states, empty states, error states for all screens
- Disclaimer text on chat screen
- About/help screen

**Acceptance criteria:**
- [ ] Full Bangla UI when language = "bn"
- [ ] Full English UI when language = "en"
- [ ] Language can be switched from settings
- [ ] All screens have proper loading and error states
- [ ] AI chat shows disclaimer: "This is guidance, not diagnosis"

---

### Slice 8.3 — Testing + deployment

**Effort:** 🟡 M (3 days)

**What to build:**
- Increase test coverage for critical paths (auth, triage safety rules, guardian privacy)
- Set up CI (GitHub Actions) for backend lint + test
- Set up CI for Flutter lint + test
- Deploy backend to Render (free → $7 always-on for pilot)
- Set up Sentry error tracking
- Set up Firebase Crashlytics
- Create Firestore security rules (deny all client access)
- Deploy Firestore indexes
- Write deployment runbook

**Acceptance criteria:**
- [ ] CI passes on PRs (backend + mobile)
- [ ] Backend deployed and healthy on Render
- [ ] Sentry captures backend errors
- [ ] Crashlytics captures Flutter crashes
- [ ] Firestore security rules deployed and verified
- [ ] All composite indexes created

---

### Slice 8.4 — Account deletion

**Effort:** 🟢 S (1 day)

**What to build:**
- **Backend:**
  - `DELETE /me` — account deletion with cascade (deletes all subcollections: medicines, dose_logs, readings, chat_sessions, pending_actions, daily_summaries, usage; revokes guardian links; deletes FCM tokens; deletes Firebase Auth user)
- **Flutter:**
  - "Delete my account" button in settings with confirmation dialog

**Acceptance criteria:**
- [ ] Patient deletes account → all data removed from Firestore
- [ ] Guardian links are revoked on deletion
- [ ] Firebase Auth user is deleted
- [ ] Confirmation dialog prevents accidental deletion

**Tests:**
- Backend: `test_delete_me_cascades`, `test_delete_me_revokes_guardian_links`

---

## Summary Timeline

| Phase | Slices | Est. effort | Cumulative |
|-------|--------|-------------|------------|
| **0: Setup** | 0.1, 0.2 | 4 days | 4 days |
| **1: Auth** | 1.1, 1.2 | 6 days | 10 days |
| **2: Medicine** | 2.1, 2.2 | 8 days | 18 days |
| **6: Guardian (connection)** | 6.1 | 4 days | 22 days |
| **2: Medicine (cron)** | 2.3 | 3 days | 25 days |
| **3: Readings** | 3.1 | 3 days | 28 days |
| **6: Guardian (dashboard)** | 6.2 | 3 days | 31 days |
| **4: Sheba AI** | 4.1, 4.2 | 10 days | 41 days |
| **Milestone M1** | — | — | **41 days** |
| **4: Sheba AI (cont.)** | 4.3, 4.4 | 6 days | 47 days |
| **5: Doctor** | 5.1, 5.2, 5.3 | 11 days | 58 days |
| **7: Emergency & Admin** | 7.1, 7.2 | 4 days | 62 days |
| **8: Polish** | 8.1, 8.2, 8.3, 8.4 | 9 days | 71 days |

**Total estimated effort: ~71 working days (~3.5–4 months at 3–4 hours/day)**

> **Note:** This is an optimistic estimate for a solo developer. Add 20–30% buffer for unknowns, debugging, and learning curves. Realistic timeline: **4–5 months**.

---

## Build Order

The recommended build order interleaves guardian and medicine features so that guardian alerts can be tested end-to-end:

```
0.1 (scaffold) → 0.2 (core infra)
  → 1.1 (auth + FCM token) → 1.2 (profile)
    → 2.1 (medicine CRUD) → 2.2 (dose tracking + adherence)
      → 6.1 (guardian connection)      ← moved earlier
        → 2.3 (missed-dose cron)       ← now has guardians to alert
        → 3.1 (readings)
          → 6.2 (guardian dashboard)
            → 4.1 (chat + LLM) → 4.2 (triage + safety)
              ─── Milestone M1 ───
              → 4.3 (medicine agent) → 4.4 (agent runtime: tool calling + confirmation)
              → 5.1 (doctor search) → 5.2 (appointments) → 5.3 (doctor match + PDF)
              → 7.1 (emergency) → 7.2 (admin panel)
              → 8.1 (notifications polish) → 8.2 (l10n + UI) → 8.3 (testing + deploy) → 8.4 (account deletion)
```

**Key change:** Guardian connection (6.1) is moved before the missed-dose cron (2.3) so that guardian alerts can be tested with real guardian links. Guardian dashboard (6.2) follows readings (3.1) since it displays reading data.
