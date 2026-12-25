# ShebaBondhu: API Specification

Version 1.0 | 22 October 2026

---

## Conventions

- **Base URL:** `https://api.shebabondhu.com` (production) / `http://localhost:8000` (dev)
- **Auth:** All endpoints require `Authorization: Bearer <firebase_id_token>` unless marked `[public]` or `[cron]`.
- **Roles:** `patient`, `guardian`, `doctor`, `admin`. Each endpoint lists its allowed roles.
- **Response format:** All responses are JSON. Errors use the standard error envelope:
  ```json
  { "error": { "code": "ERROR_CODE", "message": "Human-readable message", "details": {}, "request_id": "uuid" } }
  ```
- **Pagination:** List endpoints accept `?limit=N&cursor=<last_doc_id>` (cursor-based, Firestore-friendly).
- **Timestamps:** ISO 8601 with timezone (`2026-10-22T08:00:00+06:00`).

---

## 1. Auth Module

### 1.1 Register

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/auth/register` |
| **Auth dependency** | `get_firebase_user` (token only — no existing user doc required) |
| **Screen** | Registration Step 1 |
| **Description** | Creates the user document in Firestore after Firebase Auth sign-in. Accepted roles: `patient`, `guardian`, `doctor`. Doctors are created with `verification_status = "pending"`. |

**Request body:**

```json
{
  "name": "Rahela Begum",
  "date_of_birth": "1964-03-15",
  "gender": "female",
  "role": "patient",
  "language": "bn",
  "phone": "+8801712345678"
}
```

`role` must be one of `patient`, `guardian`, or `doctor`. The `admin` role cannot be self-assigned.

**Response (201):**

```json
{
  "uid": "firebase-uid-abc123",
  "name": "Rahela Begum",
  "role": "patient",
  "language": "bn",
  "created_at": "2026-10-22T10:00:00+06:00"
}
```

**Errors:**
- `409 ALREADY_REGISTERED` — User document already exists.
- `422 VALIDATION_ERROR` — Missing or invalid fields (including invalid role).

---

> **Auth dependency design:**
>
> - `get_firebase_user(token)` — Verifies the Firebase ID token only. Returns the decoded token (uid, email). Used by `/auth/register` where no user doc exists yet.
> - `get_current_user(token)` — Verifies the token AND loads the user doc from Firestore. Returns the full user object. Used by all other authenticated endpoints. If the user doc does not exist, the request is rejected.

---

## 2. Profile Module

### 2.1 Get current user profile

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/me` |
| **Auth dependency** | `get_firebase_user` (token only) |
| **Screen** | App startup, Profile screen |
| **Description** | Returns the user profile. Used at app startup to determine whether the user has registered. |

**Response (200):** Full user document (fields vary by role).

**Errors:**
- `404 NOT_REGISTERED` — No user document found for this Firebase UID. App should redirect to registration.

> **Note:** This endpoint returns `404 NOT_REGISTERED` (not 401) when the user has a valid Firebase token but no user doc in Firestore. This distinguishes "not registered" from "bad/expired token" (which is a 401 from the auth middleware).

---

### 2.2 Update profile

| | |
|---|---|
| **Method** | `PATCH` |
| **Path** | `/me` |
| **Roles** | `patient`, `guardian`, `doctor` |
| **Screen** | Registration Step 2, Profile edit screen |

**Request body (partial update):**

Fields allowed depend on the caller's role:
- **Common (`patient`, `guardian`, `doctor`):** `name`, `language`, `phone`
- **`patient`:** `conditions`, `allergies`, `blood_group`, `height_cm`, `weight_kg`, `emergency_contact`
- **`guardian`:** `whatsapp_number`
- **`doctor`:** `specialty` (canonical `id` from `backend/app/data/specialties.json`), `specialty_other` (required 1–100 chars when `specialty == "other"`, forbidden otherwise), `bmdc_number`, `city`, `area`, `chamber_address`, `consultation_fee`

```json
{
  "conditions": ["diabetes", "hypertension"],
  "allergies": ["penicillin"],
  "blood_group": "B+",
  "height_cm": 155,
  "weight_kg": 65,
  "emergency_contact": "+8801798765432"
}
```

**Response (200):** Updated user document.

**Errors:**
- `422 VALIDATION_ERROR` — Invalid field values.

---

### 2.3 Give consent

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/me/consent` |
| **Roles** | `patient`, `guardian`, `doctor` |
| **Screen** | Consent screen (registration) |

**Request body:**

```json
{
  "consent_given": true
}
```

**Response (200):** `{ "consent_given": true, "consent_given_at": "..." }`

---

## 3. Medicine Module

### 3.1 List medicines

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/medicines` |
| **Roles** | `patient` |
| **Screen** | Medicine tab, Home dashboard |
| **Query params** | `?active_only=true` (default: true) |

**Response (200):**

```json
{
  "medicines": [
    {
      "id": "med-001",
      "name": "Metformin",
      "dose": "500mg",
      "frequency": "twice",
      "times": ["08:00", "20:00"],
      "instructions": "After meals",
      "is_active": true
    }
  ]
}
```

---

### 3.2 Add medicine

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/medicines` |
| **Roles** | `patient` |
| **Screen** | Add medicine screen |

**Request body:**

```json
{
  "name": "Metformin",
  "dose": "500mg",
  "frequency": "twice",
  "times": ["08:00", "20:00"],
  "instructions": "After meals",
  "start_date": "2026-10-22"
}
```

**Response (201):** Created medicine document.

**Side effects:**
- Returns updated local notification schedule for the client to set.

---

### 3.3 Update medicine

| | |
|---|---|
| **Method** | `PATCH` |
| **Path** | `/medicines/{medicine_id}` |
| **Roles** | `patient` |
| **Screen** | Edit medicine screen |

---

### 3.4 Delete (deactivate) medicine

| | |
|---|---|
| **Method** | `DELETE` |
| **Path** | `/medicines/{medicine_id}` |
| **Roles** | `patient` |
| **Screen** | Medicine list |
| **Note** | Soft delete: sets `is_active = false`. |

---

### 3.5 Get today's doses

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/medicines/doses/today` |
| **Roles** | `patient` |
| **Screen** | Home dashboard, Medicine tab |

**Lazy generation:** If today's dose_log documents do not yet exist, this endpoint generates them from the patient's active medicine schedules before returning the response. Dose log IDs are deterministic: `{date}_{time}_{medicine_id}` (e.g., `20261022_0800_med-001`).

**Response (200):**

```json
{
  "date": "2026-10-22",
  "doses": [
    {
      "id": "20261022_0800_med-001",
      "medicine_id": "med-001",
      "medicine_name": "Metformin",
      "scheduled_time": "08:00",
      "status": "taken",
      "available_from": "2026-10-22T07:00:00+06:00",
      "can_undo": true,
      "taken_at": "2026-10-22T08:25:00+06:00",
      "recorded_at": "2026-10-22T08:25:05+06:00",
      "is_late": false,
      "taken_late": false,
      "recorded_after_alert": false
    },
    {
      "id": "20261022_2000_med-001",
      "medicine_id": "med-001",
      "medicine_name": "Metformin",
      "scheduled_time": "20:00",
      "status": "pending",
      "available_from": "2026-10-22T19:00:00+06:00",
      "can_undo": false,
      "taken_at": null,
      "recorded_at": null,
      "is_late": false,
      "taken_late": false,
      "recorded_after_alert": false
    }
  ],
  "summary": {
    "total": 4,
    "taken": 2,
    "missed": 0,
    "pending": 2,
    "due": 3,
    "late_count": 0,
    "adherence_pct": 67,
    "adherence_status": "yellow"
  }
}
```

> **Adherence & dose fields:** `adherence_pct` and `adherence_status` are computed only over doses already due (taken + missed + overdue pending). `due = taken + missed + (pending doses whose scheduled_time + MISSED_GRACE_MINUTES < now)`. If nothing is due yet (e.g., early morning before first dose), `adherence_pct = 100` (or `null` before first due dose) and `adherence_status = "green"`. A `taken` dose counts as taken whether late or not (`is_late` and `late_count` are informational only; `taken_late` is kept in sync with `is_late`). `available_from` is `max(start of Asia/Dhaka day, scheduled_at - DOSE_EARLY_WINDOW_MINUTES)`. `can_undo` is `true` only when `status == "taken"`, the dose's `Asia/Dhaka` date is today, and `undo_count < 3`.

---

### 3.6 Record dose (mark as taken)

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/medicines/doses` |
| **Roles** | `patient` |
| **Screen** | Home dashboard ("Taken" button), notification action |
| **Description** | Transitions a dose from `pending` or `missed` to `taken`. |

**Request body:**

```json
{
  "dose_log_id": "20261022_0800_med-001",
  "taken_at": "2026-10-22T08:25:00+06:00"
}
```

- `taken_at` (ISO 8601 timestamp, optional): defaults to `now` in `Asia/Dhaka`.
- Must be on the same `Asia/Dhaka` calendar day as the scheduled dose (`422 VALIDATION_ERROR` otherwise).
- Must not be earlier than `max(start of dose's Asia/Dhaka day, scheduled_at - DOSE_EARLY_WINDOW_MINUTES)` (`422 TOO_EARLY` with `details.available_from`).
- Must not be later than `now + 2 minutes` (`422 FUTURE_TIME`).

**Response (200):**

```json
{
  "id": "20261022_0800_med-001",
  "status": "taken",
  "taken_at": "2026-10-22T08:25:00+06:00",
  "recorded_at": "2026-10-22T08:25:05+06:00",
  "is_late": false,
  "taken_late": false,
  "recorded_after_alert": false,
  "can_undo": true
}
```

**Allowed transitions:** `pending → taken`, `missed → taken`. A second request on an already `taken` dose returns `200 OK` unchanged (idempotent, no double counting or duplicate pushes).

**`is_late` (boolean):** `true` when `taken_at > scheduled_at + MISSED_GRACE_MINUTES`. Lateness is computed from time only, never from whether the cron already marked the dose `missed` (`taken_late` is kept in sync with `is_late`).

**`recorded_after_alert` (boolean):** `true` if a `missed_dose` alert had already been sent (`missed_alert_sent_at` is set) when the dose was recorded.

**Side effects:**
- Updates `dose_logs/{dose_log_id}` (including `status_history` capped at 10 entries of `{ status, at, by }`) and `daily_summaries/{today}` in one Firestore transaction (`taken_doses += 1`, `pending_doses -= 1` or `missed_doses -= 1` depending on previous status, `late_count += 1` when `is_late` is `true`).
- After the transaction (errors never fail the request; push text is generic without medicine names and localized in `bn`/`en` by guardian language):
  - `recorded_after_alert` and not `is_late`: push type `"dose_confirmed"` (`"<name> had taken the dose (recorded late)"`), creates a `"dose_confirmed"` alert and updates the related `"missed_dose"` alert.
  - `recorded_after_alert` and `is_late`: push type `"dose_taken_late"` (`"<name> took the dose late"`), creates a `"dose_taken_late"` alert and updates the related `"missed_dose"` alert.
  - not `recorded_after_alert` and `is_late`: push type `"dose_taken_late"` (`"<name> took the dose late"`), creates a `"dose_taken_late"` alert.
  - not `recorded_after_alert` and not `is_late`: no push and no alert.

**Errors:**
- `404 NOT_FOUND` — Dose log not found.
- `422 TOO_EARLY` — `taken_at` is before `available_from` (`details.available_from` included).
- `422 FUTURE_TIME` — `taken_at` is more than 2 minutes in the future.
- `422 VALIDATION_ERROR` — Invalid `taken_at`, dose not scheduled for today, or `taken_at` not on the same `Asia/Dhaka` day as the dose.

---

### 3.7 Undo taken dose

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/medicines/doses/{dose_log_id}/undo` |
| **Roles** | `patient` (own dose only) |
| **Screen** | Home dashboard, Medicine tab |
| **Description** | Reverts a `taken` dose scheduled for today (`Asia/Dhaka`) back to `pending` (at most 3 undos per dose). |

**Response (200):**

```json
{
  "id": "20261022_0800_med-001",
  "status": "pending",
  "taken_at": null,
  "recorded_at": null,
  "is_late": false,
  "taken_late": false,
  "recorded_after_alert": false,
  "can_undo": false,
  "undo_count": 1
}
```

**Rules & Side effects:**
- Allowed only when `status == "taken"`, the dose's `scheduled_date` is today in `Asia/Dhaka`, and `undo_count < 3`.
- Updates `dose_logs/{dose_log_id}` and `daily_summaries/{today}` in one Firestore transaction:
  - Sets `status = "pending"`, clears `taken_at = null`, `recorded_at = null`, `is_late = false`, `taken_late = false`, `recorded_after_alert = false`, increments `undo_count`, and appends `{ status: "pending", at, by: "patient" }` to `status_history` (capped at 10 entries).
  - Preserves `missed_alert_sent_at` and `prealert_sent_at`.
  - Updates `daily_summaries/{today}`: `taken_doses -= 1`, `pending_doses += 1`, and `late_count -= 1` if `is_late` was `true`.
- Sends **no** push notification to guardians.
- If `missed_alert_sent_at` is set, the missed-dose cron does not send another missed alert for this dose (the dose is marked `missed` again for the guardian view only if it is overdue, without a new push).

**Errors:**
- `403 FORBIDDEN` — Caller does not have the `patient` role.
- `404 NOT_FOUND` — Dose log not found for this patient.
- `422 UNDO_LIMIT` — Dose has already been undone 3 times (`undo_count >= 3`).
- `422 VALIDATION_ERROR` — Dose is not in `taken` status or its `scheduled_date` is not today (`Asia/Dhaka`).

---

### 3.8 Get weekly adherence

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/medicines/adherence` |
| **Roles** | `patient` |
| **Screen** | Adherence screen |
| **Query params** | `?days=7` (default 7) |

**Response (200):**

```json
{
  "days": [
    { "date": "2026-10-22", "adherence_pct": 75, "status": "yellow" },
    { "date": "2026-10-21", "adherence_pct": 100, "status": "green" }
  ],
  "average_pct": 87.5
}
```

---

## 4. Reading Module

### 4.1 Add reading

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/readings` |
| **Roles** | `patient` |
| **Screen** | Add reading screen |

**Request body (sugar):**

```json
{
  "type": "sugar",
  "value": 180,
  "unit": "mg/dL",
  "context": "fasting",
  "measured_at": "2026-10-22T07:00:00+06:00",
  "notes": ""
}
```

- `type`: `"sugar"` or `"bp"` (required).
- Sugar fields:
  - `value` (number, required): stored as entered together with `unit`.
  - `unit` (string, required): `"mg/dL"` or `"mmol/L"`.
  - Valid ranges (inclusive): `20–600` for `"mg/dL"`, `1.1–33.3` for `"mmol/L"`.
  - `context` (string, optional): `"fasting"` | `"after_meal"` | `"random"` (sugar only).

**Request body (blood pressure):**

```json
{
  "type": "bp",
  "systolic": 140,
  "diastolic": 90,
  "measured_at": "2026-10-22T07:00:00+06:00",
  "notes": ""
}
```

- Blood pressure fields:
  - `systolic` (integer, required): `60–300` mmHg.
  - `diastolic` (integer, required): `30–200` mmHg.
  - `systolic` must be strictly greater than `diastolic` (`systolic > diastolic`).
  - Stored `unit` is `"mmHg"`.

**Common fields:**
- `measured_at` (ISO 8601 timestamp, optional): defaults to `now` in `Asia/Dhaka` (`+06:00`). Rejected if more than `5 minutes` in the future or older than `30 days`.
- `notes` (string, optional): optional user note.
- `location` (object, optional): `{ "lat": number, "lng": number }` (`lat` in `-90..90`, `lng` in `-180..180`), preserved for emergency guardian alerts if the reading triggers a RED rule.

**Response (201):** Created reading document with triage/alert flags.

```json
{
  "id": "read-001",
  "type": "sugar",
  "value": 180,
  "unit": "mg/dL",
  "systolic": null,
  "diastolic": null,
  "context": "fasting",
  "measured_at": "2026-10-22T07:00:00+06:00",
  "notes": "",
  "created_at": "2026-10-22T07:05:00+06:00",
  "severity": "green",
  "show_emergency_actions": false,
  "guardian_notified": false,
  "has_guardians": false
}
```

- `severity`: `"green"` | `"red"`
- `show_emergency_actions`: `true` when `severity == "red"`, otherwise `false`.
- `guardian_notified`: `true` if at least one active guardian push was sent, otherwise `false`.
- `has_guardians`: `true` if the patient has at least one active guardian link, otherwise `false`.

**Side effects:**
- Atomically updates `daily_summaries/{date}` (where `{date}` is `measured_at`'s `YYYY-MM-DD` date in `Asia/Dhaka`) in the same Firestore transaction (`latest_sugar: { value, unit, context, measured_at }` or `latest_bp: { systolic, diastolic, measured_at }`). A backdated reading does not overwrite a newer `measured_at` already stored on that date.
- Calls `raise_reading_event(reading)` after every successful `POST`: evaluates the recorded reading against the threshold rules in `backend/app/agents/triage_rules.json` (`sugar_critical`: `> 400` or `< 50` mg/dL, converting `mmol/L` via `1 mmol/L = 18 mg/dL`; `bp_crisis`: `systolic > 180` or `diastolic > 120` mmHg). `RED` runs through the emergency guardian alert pipeline (`source: "reading"`) with `EMERGENCY_ALERT_COOLDOWN_MINUTES` cooldown. Hook failures are caught and logged without health data and never fail `POST /readings`.

**Errors:**
- `422 VALIDATION_ERROR` — Invalid `type` or `unit`, sugar value outside valid range for the given unit (`20–600` mg/dL or `1.1–33.3` mmol/L), BP `systolic`/`diastolic` out of range or `systolic <= diastolic`, or `measured_at` more than 5 minutes in the future or older than 30 days.

---

### 4.2 Get readings

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/readings` |
| **Roles** | `patient` (guardians get no access to this endpoint) |
| **Screen** | Reading history screen |
| **Query params** | `?type=sugar&days=7` (`type`: optional `"sugar"` or `"bp"`; `days`: default `7`, min `1`, max `90`) |

Returns the patient's own readings within `[now - days, now]`, ordered newest first (`measured_at` DESC).

**Response (200) for `type=sugar`:**

```json
{
  "readings": [ ... ],
  "trend": {
    "type": "sugar",
    "unit": "mmol/L",
    "count": 3,
    "average": 8.9,
    "min": 7.5,
    "max": 10.0,
    "diastolic": null,
    "direction": "up"
  }
}
```

**Response (200) for `type=bp`:**

```json
{
  "readings": [ ... ],
  "trend": {
    "type": "bp",
    "unit": "mmHg",
    "count": 3,
    "average": 136.7,
    "min": 130.0,
    "max": 145.0,
    "diastolic": {
      "average": 86.7,
      "min": 82.0,
      "max": 92.0
    },
    "direction": "stable"
  }
}
```

**Trend rules:**
- If `type` query parameter is omitted, `trend` is `null`.
- For `type=sugar` with mixed units, all values are converted to the `unit` of the **most recent** reading (`1 mmol/L = 18 mg/dL`) before computing `count`, `average`, `min`, `max` (rounded to 1 decimal place), and `direction`.
- For `type=bp`, `average`, `min`, `max`, and `direction` are computed on `systolic` (`unit: "mmHg"`), with `diastolic` stats in `diastolic: { average, min, max }`.
- If `count == 0` for the requested `type`, `count` is `0` and `average`, `min`, `max`, `direction` (and `unit` for sugar, `diastolic` for bp) are `null`.
- `direction` (`"up"` | `"down"` | `"stable"`): sort readings chronologically (oldest to newest). If `< 2` readings, `"stable"`. Otherwise compare symmetric halves `k = count // 2`: `older_mean = mean(values[:k])`, `newer_mean = mean(values[-k:])`, `pct_change = (newer_mean - older_mean) / older_mean`. `pct_change > 0.05` is `"up"`, `pct_change < -0.05` is `"down"`, otherwise `"stable"`.

---

## 5. Chat Module (Sheba AI)

### 5.1 Send message

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/chat/messages` |
| **Roles** | `patient` |
| **Screen** | Sheba AI chat screen |
| **Rate limit** | 50 messages/user/day |

**Request body:**

```json
{
  "session_id": "session-001",
  "message": "আমার মাথা ঘুরছে, সুগার ৩২০",
  "location": { "lat": 23.8103, "lng": 90.4125 }
}
```

If `session_id` is null, a new session is created.

`content` is also accepted as an alias for `message`.

`location` is optional. If provided, the coordinates are validated and preserved for emergency alert handling.

**Pipeline behavior (Slice 4.4):**
- **RED safety rules run first:** Never wait for confirmation; any RED reading or symptom triggers the emergency pipeline immediately.
- **Deterministic yes/no check:** If an unexpired `pending` action exists in the session and the message matches a curated yes/no word (`bn`/`en`/`banglish`, `confirmation_words.json`), the pending action is confirmed or cancelled immediately without an LLM call. Any other text is treated as a new message.
- **Deterministic reads (Slice 4.3):** Strict whole-phrase medicine schedule/status/list queries and the fixed interaction phrase (`"Check a medicine / ওষুধ মিলিয়ে দেখুন"`) matching `medicine_intents.json` (and containing no symptom keywords or bare generic words) are answered directly via `medicine_reads.py` / `interactions.py` with zero LLM call, do not increment the 50-messages/day quota, and work even when the LLM is unavailable or not configured.
- **Single LLM tool-calling call** (`google-genai` `FunctionCallingConfigMode.ANY`, `AutomaticFunctionCallingConfig(disable=True)`): ordinary replies use `reply(severity, reason_code, text)`; read tools (`get_today_doses`, `list_medicines`, `check_interactions`, `get_latest_readings`, `search_doctors`, `suggest_doctors`, `generate_doctor_summary`, `list_appointments`) execute via Service and format deterministically (`search_doctors` returns up to 5 verified doctors in `doctor_results` and saves `last_doctor_ids` / `last_doctor_results` on the session document; `suggest_doctors` returns up to 5 verified doctors with plain localized `reason` values using the deterministic Doctor Match service and no LLM call; `generate_doctor_summary` returns a client-side `action: { type: "open_summary_pdf", days, note }` so the app can call `POST /pdf/doctor-summary`); write tools (`add_medicine`, `update_medicine`, `deactivate_medicine`, `record_reading`, `mark_dose_taken`, `undo_dose`, `request_appointment`) stage a confirmation card in `pending_action` (up to 5 items as one action, 10-minute expiry, cancelling any previous pending action in the same session). `request_appointment` resolves the doctor only from the session's last `search_doctors` results, always keeps `allow_summary = false`, and uses today's `Asia/Dhaka` date and weekday injected into the tool-calling system prompt to convert relative dates before backend validation.
- **Voice input:** Speech-to-text transcripts use this same endpoint and may be auto-sent because writes always require explicit confirmation.

**Response (200):**

```json
{
  "session_id": "session-001",
  "user_message": {
    "id": "msg-001",
    "role": "user",
    "content": "আমার মাথা ঘুরছে, সুগার ৩২০",
    "created_at": "2026-10-22T14:00:00+06:00"
  },
  "assistant_message": {
    "id": "msg-002",
    "role": "assistant",
    "content": "জরুরি সতর্কতা: ...",
    "severity": "red",
    "metadata": {
      "reason_code": "sugar_high_with_symptoms",
      "show_emergency_actions": true,
      "suggest_doctor": false,
      "notify_guardian": true
    },
    "created_at": "2026-10-22T14:00:02+06:00"
  },
  "severity": "red",
  "reason_code": "sugar_high_with_symptoms",
  "agent": "triage",
  "suggested_action": null,
  "show_emergency_actions": true,
  "suggest_doctor": false,
  "guardian_notified": true,
  "has_guardians": true,
  "pending_action": null,
  "doctor_results": null,
  "doctor_suggestions": null,
  "action": null
}
```

When a write tool is proposed, `pending_action` contains the localized confirmation card:

```json
{
  "id": "act-001",
  "title": "Add Medicine",
  "fields": [
    { "label": "Name", "value": "Metformin" },
    { "label": "Dose", "value": "500mg" },
    { "label": "Times", "value": "08:00 (suggested time), 21:00 (suggested time)" }
  ],
  "warnings": [],
  "expires_at": "2026-10-22T14:10:00+06:00"
}
```

- `severity`: `"green"` | `"yellow"` | `"red"` (stored on `assistant_message.severity` and returned at the top level).
- `reason_code`: short machine-readable classification/rule identifier.
- `agent`: `"medicine"` | `"doctor"` | `"general"` | `"triage"` indicating which capability handled the turn.
- `suggested_action`: `"open_medicine_tab"` or `null` (hint for the mobile UI when medicine schedule/interaction reads or actions occur).
- `show_emergency_actions`: `true` when `severity == "red"`, otherwise `false`.
- `suggest_doctor`: `true` when `severity == "yellow"`, otherwise `false`.
- `guardian_notified`: `true` if at least one active guardian push was sent, otherwise `false`.
- `has_guardians`: `true` if the patient has at least one active guardian link, otherwise `false`.
- `pending_action`: optional object `{ id, title, fields, warnings, expires_at }` (`null` when no write action is awaiting confirmation). `fields` is a list of `{ label, value }` pairs; `warnings` is a list of warning strings (e.g., `"Change only if your doctor told you to"` on dose changes, or verified drug interaction warnings on `add_medicine`).
- `doctor_results`: optional list of up to 5 `{ id, name, specialty, specialty_id, area, city, fee, reason }` doctor cards when `search_doctors` (without `reason`) or `suggest_doctors` (with plain localized `reason`) runs (`null` on non-doctor turns).
- `doctor_suggestions`: optional list of up to 3 `{ id, name, specialty, specialty_id, area, city, fee, reason }` cards automatically attached by calling the deterministic Doctor Match service when `severity == "yellow"` and `suggest_doctor == true` (`null` otherwise; lookup errors are swallowed and logged without health data so the chat request never fails).
- `action`: optional client-side action object `{ "type": "open_summary_pdf", "days": 14, "note": null }` returned by the read-only `generate_doctor_summary` tool so the app can call `POST /pdf/doctor-summary` (`null` on other turns).

**Side effects:**
- `RED` with `notify_guardian == true`: creates an `"emergency"` alert (`patient_id`, `created_at`, `source: "chat"`, optional `location`, `latest_reading` snapshot `{ value, unit, measured_at }`, `severity: "red"`), marks `has_emergency = true` on today's `daily_summaries/{today}`, and sends one generic lock-screen push (`title: "<patient name> may need urgent help"`, `body: "Open ShebaBondhu for details"`, `data: { "type": "emergency", "patient_id": ..., "alert_id": ... }`) to all active guardians, subject to `EMERGENCY_ALERT_COOLDOWN_MINUTES` (default `10` minutes) per-patient cooldown. No symptoms, chat text, or medicine names are included in the push or stored in any alert field.
- `RED` for `self_harm` (`notify_guardian == false`): creates no guardian alert and sends no push; logs only the rule ID.
- `YELLOW` (`suggest_doctor == true`): creates a `"triage_yellow"` alert (`severity: "yellow"`) and sends one generic push (`title: "<patient name> may need to see a doctor soon"`, `body: "Open ShebaBondhu for details"`, `data: { "type": "triage_yellow", "patient_id": ..., "alert_id": ... }`) to active guardians with a 6-hour per-patient cooldown and no symptom or chat details.
- Having no active guardians or push delivery failures never fail the request; `guardian_notified` and `has_guardians` report the actual outcome.

**Errors:**
- `429 RATE_LIMITED` — Daily message limit exceeded.
- `503 LLM_NOT_CONFIGURED` — LLM provider settings are missing for messages that reach Step 4. (Deterministic RED rules, yes/no action confirmation, and the Slice 4.3 medicine read fast path all succeed without a configured LLM. If the LLM is configured but unavailable at runtime, the Triage Agent falls back to rule severity and the safe fallback message from `docs/architecture.md` section 9.4 with `200 OK`.)

---

### 5.2 Get chat sessions

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/chat/sessions` |
| **Roles** | `patient` |
| **Screen** | Chat screen (session list) |
| **Query params** | `?limit=10&cursor=<id>` |

**Response (200):**

```json
{
  "sessions": [
    {
      "id": "session-001",
      "title": "মাথা ঘোরা নিয়ে",
      "last_severity": "red",
      "message_count": 12,
      "updated_at": "2026-10-22T14:05:00+06:00"
    }
  ]
}
```

---

### 5.3 Get session messages

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/chat/sessions/{session_id}/messages` |
| **Roles** | `patient` |
| **Screen** | Chat screen (message history) |
| **Query params** | `?limit=50&cursor=<id>` |

---

### 5.4 Confirm pending action

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/chat/actions/{action_id}/confirm` |
| **Roles** | `patient` (own actions only) |
| **Screen** | Sheba AI chat screen (confirmation card "Confirm" button) |
| **Description** | Executes a staged `pending` action through the same service functions as the REST API, stores the result message in the chat session, and returns the result. |

**Request body:** empty (no body required).

**Behavior:**
- **Idempotent:** If `status == "confirmed"`, returns `200 OK` with the previously stored `result` and `assistant_message` without re-executing the write.
- **Expiry check:** If `status == "pending"` and `now > expires_at` (10 minutes), marks the action `status = "expired"` and returns `409 ACTION_EXPIRED`.
- **Service execution:** Runs the registered tool executor(s) for all items in the action using the authenticated patient's `uid` (same validation, transactions, dose rules, and hooks—such as `raise_reading_event` on `record_reading`).
- **Session persistence:** Saves the confirmation result as an assistant message in `chat_sessions/{session_id}/messages` and updates `pending_actions/{action_id}` with `status = "confirmed"`, `result`, and `confirmed_at`.
- If execution fails due to a service/domain error, marks `status = "failed"` and returns the error.

**Response (200):**

```json
{
  "action_id": "act-001",
  "status": "confirmed",
  "session_id": "session-001",
  "result": {
    "message": "Metformin (500mg) added at 08:00 and 21:00.",
    "items": [
      { "medicine_id": "med-001", "name": "Metformin" }
    ]
  },
  "assistant_message": {
    "id": "msg-003",
    "role": "assistant",
    "content": "Metformin (500mg) added at 08:00 and 21:00.",
    "severity": "green",
    "metadata": {
      "action_id": "act-001",
      "action_status": "confirmed",
      "tool": "add_medicine"
    },
    "created_at": "2026-10-22T14:01:00+06:00"
  },
  "severity": "green",
  "show_emergency_actions": false,
  "guardian_notified": false
}
```

**Errors:**
- `403 FORBIDDEN` — Caller does not have the `patient` role.
- `404 NOT_FOUND` — Pending action does not exist for this user.
- `409 ACTION_EXPIRED` — Action has passed its 10-minute `expires_at` window (or already has `status == "expired"`).
- `409 ACTION_ALREADY_DONE` — Action is already `cancelled` or `failed`.

---

### 5.5 Cancel pending action

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/chat/actions/{action_id}/cancel` |
| **Roles** | `patient` (own actions only) |
| **Screen** | Sheba AI chat screen (confirmation card "Cancel" button) |
| **Description** | Cancels a staged `pending` action without modifying domain data and stores a cancellation note in the chat session. |

**Request body:** empty (no body required).

**Behavior:**
- **Idempotent:** If `status == "cancelled"`, returns `200 OK` with the stored cancellation state without adding duplicate messages.
- **Expiry check:** If `status == "pending"` and `now > expires_at`, marks `status = "expired"` and returns `409 ACTION_EXPIRED`.
- Marks `status = "cancelled"` and saves an assistant cancellation message in `chat_sessions/{session_id}/messages`.

**Response (200):**

```json
{
  "action_id": "act-001",
  "status": "cancelled",
  "session_id": "session-001",
  "assistant_message": {
    "id": "msg-003",
    "role": "assistant",
    "content": "Okay, I cancelled that change.",
    "severity": "green",
    "metadata": {
      "action_id": "act-001",
      "action_status": "cancelled",
      "tool": "add_medicine"
    },
    "created_at": "2026-10-22T14:01:00+06:00"
  }
}
```

**Errors:**
- `403 FORBIDDEN` — Caller does not have the `patient` role.
- `404 NOT_FOUND` — Pending action does not exist for this user.
- `409 ACTION_EXPIRED` — Action has passed `expires_at` (or has `status == "expired"`).
- `409 ACTION_ALREADY_DONE` — Action is already `confirmed` or `failed`.

---

## 6. Doctor Module

### 6.1 Search doctors

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/doctors/search` |
| **Roles** | `patient`, `guardian`, `doctor` |
| **Screen** | Doctor search screen |
| **Query params** | `?specialty=<id>&city=<city>&area=<area>&name=<prefix>&limit=20&cursor=<last_doc_id>` (`limit` default `20`, max `50`; `name` is a case-insensitive prefix match on `name_lower`; `city`/`area` are case-insensitive) |

**Response (200):**

```json
{
  "doctors": [
    {
      "id": "uid-dr-nasrin",
      "name": "Dr. Nasrin Akter",
      "specialty": "medicine",
      "specialty_name": "Medicine",
      "specialty_en": "Medicine",
      "specialty_bn": "মেডিসিন",
      "city": "Dhaka",
      "area": "Dhanmondi",
      "chamber_address": "Lab Aid Hospital, Dhanmondi",
      "consultation_fee": "800 BDT"
    }
  ],
  "next_cursor": null
}
```

**Note:**
- Results are ordered alphabetically by `name` (case-insensitive).
- **Visibility rule:** ONLY doctors with `verification_status == "approved"` and `is_active == true` ever appear. Pending, rejected, or deactivated doctors never appear.
- **Public allowlist:** Returns ONLY `id`, `name`, `specialty`, `specialty_name`, `specialty_en`, `specialty_bn`, `city`, `area`, `chamber_address`, `consultation_fee`. NEVER returns `email`, `phone`, `date_of_birth`, `uid`, `bmdc_number`, FCM tokens, or verification internals/documents.

---

### 6.2 Get doctor profile

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/doctors/{doctor_id}` |
| **Roles** | `patient`, `guardian`, `doctor` |
| **Screen** | Doctor profile screen |

**Response (200):** Public doctor profile object using the same strict allowlist as `GET /doctors/search`.

**Errors:**
- `404 NOT_FOUND` — Doctor does not exist, or is pending, rejected, deactivated, or not a doctor account.

---

### 6.3 Update doctor profile

| | |
|---|---|
| **Method** | `PATCH` |
| **Path** | `/doctors/me` (served via `PATCH /me` in Section 2.2) |
| **Roles** | `doctor` |
| **Screen** | Doctor profile edit |

> **Note:** Doctor profile updates are handled via `PATCH /me` (Section 2.2, implemented in Slice 1.2) as the single profile update endpoint. `specialty` must be a valid `id` from `backend/app/data/specialties.json` (or `"other"` with `specialty_other`).

**Request body:**

```json
{
  "specialty": "medicine",
  "chamber_address": "Lab Aid Hospital, Dhanmondi",
  "consultation_fee": "800 BDT",
  "city": "Dhaka",
  "area": "Dhanmondi"
}
```

---

### 6.4 Get doctor suggestions (deterministic, no LLM)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/doctors/suggestions` |
| **Roles** | `patient` only (`guardian` and `doctor` receive `403 FORBIDDEN`) |
| **Screen** | Chat screen (after yellow triage), Doctor tab |

Deterministically recommends verified, active doctors without any LLM call (no personal data is ever sent to an LLM). Uses:
1. The patient's latest `yellow` or `green` triage `reason_code` (from stored assistant message metadata, never reading chat text),
2. The patient's recorded `conditions` (from the profile checklist), and
3. The patient's `city` (if present on the profile).

Maps reason codes and conditions through `backend/app/data/specialty_hints.json` (`REVIEW`) to up to 2 canonical specialty IDs from `backend/app/data/specialties.json` (falling back to `general_physician` / `medicine` for anything unmapped or empty). Returns up to 5 active, approved doctors using the exact same public allowlist as `GET /doctors/search` plus a plain localized `reason` per doctor, ordered by city match first, then specialty priority, then name.

**Response (200):**

```json
{
  "suggestions": [
    {
      "id": "uid-dr-nasrin",
      "name": "Dr. Nasrin Akter",
      "specialty": "diabetes_endocrinology",
      "specialty_name": "Diabetes & Endocrinology",
      "specialty_en": "Diabetes & Endocrinology",
      "specialty_bn": "ডায়াবেটিস ও এন্ডোক্রাইনোলজি",
      "city": "Dhaka",
      "area": "Dhanmondi",
      "chamber_address": "Lab Aid Hospital, Dhanmondi",
      "consultation_fee": "800 BDT",
      "reason": "Matches your recorded diabetes"
    }
  ],
  "specialties": ["diabetes_endocrinology", "medicine"]
}
```

---

## 7. Appointment Module

### 7.1 Request appointment

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/appointments` |
| **Roles** | `patient` only (`guardian` and `doctor` receive `403 FORBIDDEN`) |
| **Screen** | Doctor profile screen |

**Request body:**

```json
{
  "doctor_id": "uid-dr-nasrin",
  "preferred_date": "2026-10-25",
  "preferred_time": "morning",
  "reason": "High sugar, need consultation",
  "allow_summary": false
}
```

- `doctor_id` (string, required): must belong to an active, approved doctor (`role == "doctor"`, `verification_status == "approved"`, `is_active == true`), else `404 NOT_FOUND`.
- `preferred_date` (string, required): `"YYYY-MM-DD"` in `Asia/Dhaka`; must not be in the past (`< today`) and must be at most 60 days ahead (`<= today + 60 days`), else `422 VALIDATION_ERROR`.
- `preferred_time` (string, optional): `"morning"` | `"afternoon"` | `"evening"` or exact 24-hour `"HH:MM"`.
- `reason` (string, required): trimmed non-empty text, max 300 characters (`422 VALIDATION_ERROR`).
- `allow_summary` (boolean, optional, default `false`): whether the patient allows the doctor to view their health summary PDF.

**Limits (enforced atomically inside a Firestore transaction; computed-expired requests do not count as open):**
- At most **3** open (`requested` or `confirmed`) appointments per patient in total → `409 APPOINTMENT_LIMIT_REACHED`.
- At most **1** open appointment per `(patient_id, doctor_id)` pair → `409 DUPLICATE_OPEN_APPOINTMENT`.

**Response (201):** Patient appointment view:

```json
{
  "id": "appt-001",
  "doctor_id": "uid-dr-nasrin",
  "doctor_name": "Dr. Nasrin Akter",
  "specialty": "medicine",
  "specialty_name": "Medicine",
  "status": "requested",
  "preferred_date": "2026-10-25",
  "preferred_time": "morning",
  "scheduled_at": null,
  "reason": "High sugar, need consultation",
  "allow_summary": false,
  "status_reason": null,
  "cancelled_by": null,
  "created_at": "2026-10-22T10:00:00+06:00",
  "updated_at": "2026-10-22T10:00:00+06:00"
}
```

**Side effects:**
- Sends a generic localized FCM push (in the doctor's language, without patient name or reason) to the doctor with `data: { "type": "appointment", "appointment_id": "..." }`. Push failures never fail the request.

---

### 7.2 List appointments

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/appointments` |
| **Roles** | `patient`, `doctor` (`guardian` receives `403 FORBIDDEN`) |
| **Screen** | Appointment list (patient), Doctor dashboard |
| **Query params** | `?status=requested&limit=20&cursor=<last_appointment_id>` (`status` optional: `requested|confirmed|rejected|cancelled|completed|expired`; `limit` 1–50, default 20) |

Returns appointments owned by the caller, ordered newest first (`created_at` DESC), with cursor pagination (`{ "appointments": [...], "next_cursor": ... }`).
- **Computed expiry (no cron):** Any stored `requested` appointment whose `preferred_date` is earlier than today in `Asia/Dhaka` is returned with `status: "expired"`.
- **Patient view fields:** `id`, `doctor_id`, `doctor_name`, `specialty`, `specialty_name`, `status`, `preferred_date`, `preferred_time`, `scheduled_at`, `reason`, `allow_summary`, `status_reason`, `cancelled_by`, `created_at`, `updated_at`.
- **Doctor view allowlist:** Returns ONLY `id`, `patient_id`, `patient_name`, `patient_age` (computed from `date_of_birth`), `patient_gender`, `reason`, `preferred_date`, `preferred_time`, `scheduled_at`, `status`, `allow_summary`, `status_reason`, `cancelled_by`, `created_at`, `updated_at`. **NEVER** returns `email`, `phone`, `date_of_birth`, health profile (`conditions`, `allergies`, `blood_group`, `height_cm`, `weight_kg`, `emergency_contact`), readings, medicines, chats, or FCM tokens.

---

### 7.3 Get appointment detail

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/appointments/{appointment_id}` |
| **Roles** | `patient`, `doctor` (own appointments only; `403 FORBIDDEN` for another user's appointment or for `guardian`; `404 NOT_FOUND` if missing) |
| **Screen** | Appointment detail |

Returns the role-appropriate allowlisted appointment view (same shape as `GET /appointments`, with computed `"expired"` status where applicable).
- **Patient-only audit field:** Additionally returns `summary_last_viewed_at` (ISO 8601 `Asia/Dhaka` timestamp of the latest `summary_access_logs` entry for this appointment, or `null` if the doctor has never downloaded the summary). Never exposes any other doctor data.
- **Doctor view allowlist:** Does **not** include `summary_last_viewed_at`, and doctors cannot read `summary_access_logs`.

---

### 7.4 Confirm appointment

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/appointments/{appointment_id}/confirm` |
| **Roles** | `doctor` only (must own the appointment and still have `verification_status == "approved"` and `is_active == true`, else `403 FORBIDDEN`) |
| **Screen** | Doctor dashboard |

**Request body (optional):**

```json
{
  "scheduled_at": "2026-10-25T10:00:00+06:00"
}
```

- If `scheduled_at` is omitted, defaults in `Asia/Dhaka` to `preferred_date` combined with `preferred_time` (`HH:MM` if exact, `"morning" → "09:00"`, `"afternoon" → "15:00"`, `"evening" → "18:00"`, omitted → `"10:00"`).
- `scheduled_at` must be strictly in the future (`> now`), else `422 VALIDATION_ERROR`.
- **Transaction transition:** `requested → confirmed` only. Any other effective status (including `confirmed`, terminal states, or computed `expired`) returns `409 INVALID_TRANSITION` with `details.current_status`.
- Appends `{ status: "confirmed", at, by: "doctor" }` to `status_history` (capped at 10 entries).
- **Side effects:** Sends a generic localized FCM push to the patient (`data: { "type": "appointment", "appointment_id": "..." }`).

---

### 7.5 Reject appointment

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/appointments/{appointment_id}/reject` |
| **Roles** | `doctor` only (own appointment, must still be approved & active) |
| **Screen** | Doctor dashboard |

**Request body (optional):**

```json
{
  "reason": "Doctor unavailable on this date"
}
```

- `reason` is optional (trimmed, max 300 characters).
- **Transaction transition:** `requested → rejected` only; any other effective status returns `409 INVALID_TRANSITION` with `details.current_status`.
- Appends `{ status: "rejected", at, by: "doctor" }` to `status_history` (capped at 10 entries).
- **Side effects:** Sends a generic localized FCM push to the patient (`data: { "type": "appointment", "appointment_id": "..." }`).

---

### 7.6 Cancel appointment

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/appointments/{appointment_id}/cancel` |
| **Roles** | `patient`, `doctor` (own appointment only) |
| **Screen** | Appointment detail, Doctor dashboard |

**Request body (optional):**

```json
{
  "reason": "Rescheduling to next week"
}
```

- `reason` is optional (trimmed, max 300 characters).
- **Transaction transitions:**
  - `patient`: `requested → cancelled` or `confirmed → cancelled`.
  - `doctor`: `confirmed → cancelled` only.
  - Any other effective status returns `409 INVALID_TRANSITION` with `details.current_status`.
- Appends `{ status: "cancelled", at, by: "patient" | "doctor" }` to `status_history` (capped at 10 entries).
- **Side effects:** Sends a generic localized FCM push to the other party (`data: { "type": "appointment", "appointment_id": "..." }`).

---

### 7.7 Complete appointment

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/appointments/{appointment_id}/complete` |
| **Roles** | `doctor` only (own appointment) |
| **Screen** | Doctor dashboard |

- **Transaction transition:** `confirmed → completed` only, and only when `now >= scheduled_at`; otherwise returns `409 INVALID_TRANSITION` with `details.current_status` (and `details.scheduled_at` if before `scheduled_at`).
- Appends `{ status: "completed", at, by: "doctor" }` to `status_history` (capped at 10 entries).

---

### 7.8 Update summary permission

| | |
|---|---|
| **Method** | `PATCH` |
| **Path** | `/appointments/{appointment_id}/summary-permission` |
| **Roles** | `patient` only (own appointment) |
| **Screen** | Appointment detail |

**Request body:**

```json
{
  "allow_summary": true
}
```

- `allow_summary` is a required strict boolean.
- Allowed only while the appointment's effective status is `requested` or `confirmed` (enforced in a Firestore transaction); terminal or expired appointments return `409 INVALID_TRANSITION` with `details.current_status`.

---

### 7.9 Create prescription (text-only)

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/appointments/{appointment_id}/prescriptions` |
| **Roles** | `doctor` only (must own the appointment; appointment effective status must be `confirmed` or `completed`) |
| **Screen** | Doctor dashboard |
| **Note** | Phase 1: text-only prescription. Doctors can never add medicines directly to `users/{patient_id}/medicines`. |

**Request body:**

```json
{
  "items": [
    {
      "medicine_name": "Amlodipine",
      "dose_text": "5mg",
      "times": ["08:00"],
      "instructions": "Before breakfast",
      "duration_days": 30
    }
  ],
  "doctor_note": "Continue Metformin. Add Amlodipine for BP control."
}
```

- `items` (array, required): 1–10 items. Each item has:
  - `medicine_name` (string, required, trimmed non-empty, max 200 chars)
  - `dose_text` (string, optional, max 100 chars)
  - `times` (array of `"HH:MM"` strings OR non-empty string frequency note such as `"1+0+1"` or `"twice daily"`), or `frequency_note` (optional when `times` is provided)
  - `instructions` (string, optional, max 300 chars)
  - `duration_days` (integer `1–365`, optional) OR `end_date` (`"YYYY-MM-DD"`, optional, not in the past; cannot provide both)
- `doctor_note` (string, optional, trimmed, max 500 characters).

**Response (201):** Created prescription (`status: "sent"`, fixed `disclaimer`).

**Errors:**
- `403 FORBIDDEN` — Caller is not a doctor or does not own the appointment.
- `404 NOT_FOUND` — Appointment not found.
- `409 INVALID_TRANSITION` — Appointment is not in `confirmed` or `completed` status (e.g. `requested`, `cancelled`, `rejected`, `expired`).
- `422 VALIDATION_ERROR` — >10 items, 0 items, `doctor_note` > 500 chars, or invalid item schedule/dates.

**Side effects:**
- Sends a generic localized FCM push (in the patient's language, **no medicine names** or doctor notes) to the patient with `data: { "type": "prescription", "prescription_id": "...", "appointment_id": "..." }`.

---

### 7.10 List prescriptions

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/prescriptions` |
| **Roles** | `patient` (own), `doctor` (own created); `guardian` receives `403 FORBIDDEN` |
| **Query params** | `?status=sent\|confirmed\|declined&limit=20&cursor=<last_prescription_id>` |

Returns `{ "prescriptions": [...], "next_cursor": ... }` ordered newest first (`created_at` DESC).

---

### 7.11 Get prescription detail (review data)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/prescriptions/{prescription_id}` |
| **Roles** | `patient` (own) or `doctor` (own created); others receive `403 FORBIDDEN` |
| **Screen** | Prescription review screen |

**Patient review fields:**
- `doctor_name`, `appointment_date`, `items`, `doctor_note`, `status`
- `interaction_notes`: interaction notes from the shared verified-only interaction engine (Slice 4.3, `verified == true` entries only) between each prescription item and the patient's active medicines (never claims any combination is safe)
- `interaction_advice`: fixed interaction advice sentence (`"This list is small and not complete. No warning does not mean it is safe. Please ask your doctor or pharmacist."` / Bangla equivalent)
- `disclaimer`: fixed line `"This is the medicine list shared by your doctor through ShebaBondhu. It is not an official prescription; keep your official prescription."` (Bangla equivalent when `language == "bn"`)

---

### 7.12 Confirm prescription (patient)

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/prescriptions/{prescription_id}/confirm` |
| **Roles** | `patient` only (own prescription) |
| **Screen** | Prescription review screen |

**Request body (optional):**

```json
{
  "selected_item_ids": ["item-1"]
}
```

- If `selected_item_ids` is omitted, all items are selected.
- For each selected item, checks whether an active medicine with the same normalized name already exists for the patient:
  - If duplicate: returns `{ "item_id", "medicine_name", "status": "skipped_duplicate", "reason": "..." }` in `skipped` without adding it.
  - Otherwise: calls `MedicineService.create_medicine(...)` (the same service function used by `POST /medicines` and `add_medicine`, generating today's dose logs and daily summary).
- **Idempotent:** A second `POST /confirm` on an already `confirmed` prescription returns `200 OK` with the stored result without re-adding medicines or sending duplicate pushes.
- Transitions `sent → confirmed` (`409 INVALID_TRANSITION` if `declined`).
- **Side effects:** Sends a generic localized FCM push (no medicine names) to the doctor.

**Response (200):**

```json
{
  "prescription_id": "rx-abc123",
  "status": "confirmed",
  "confirmed_at": "2026-12-08T10:30:00+06:00",
  "selected_item_ids": ["item-1", "item-2"],
  "added": [ ... ],
  "skipped": [
    {
      "item_id": "item-2",
      "medicine_name": "Metformin",
      "status": "skipped_duplicate",
      "reason": "An active medicine with the same name already exists"
    }
  ]
}
```

---

### 7.13 Decline prescription (patient)

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/prescriptions/{prescription_id}/decline` |
| **Roles** | `patient` only (own prescription) |
| **Screen** | Prescription review screen |

- Transitions `sent → declined` (idempotent if already `declined`; `409 INVALID_TRANSITION` if already `confirmed`).
- Sends a generic localized FCM push (no medicine names) to the doctor on transition.

**Response (200):** `{ "prescription_id": "rx-abc123", "status": "declined", "declined_at": "..." }`

---

## 8. Guardian Module

### 8.1 Generate invite code

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/guardian/invite-code` |
| **Roles** | `patient` |
| **Screen** | Family tab (invite screen) |

**Response (201):**

```json
{
  "code": "A7X9K2BM",
  "expires_at": "2026-10-24T10:00:00+06:00"
}
```

Code is a random 8-character alphanumeric string. Invalidates any previous active code.

---

### 8.2 Connect with invite code

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/guardian/connect` |
| **Roles** | `guardian` |
| **Screen** | Family tab (connect screen) |

**Request body:**

```json
{
  "invite_code": "RAHELA-7X9K"
}
```

**Response (201):** Guardian link document (status: "pending").

**Side effects:**
- Patient receives FCM notification to accept/decline.

**Errors:**
- `404 CODE_NOT_FOUND` — Invalid or expired code.
- `409 ALREADY_CONNECTED` — Guardian already linked to this patient.
- `429 RATE_LIMITED` — More than 5 failed connect attempts per hour for this guardian.

---

### 8.3 Accept/decline guardian request

| | |
|---|---|
| **Method** | `PATCH` |
| **Path** | `/guardian/links/{link_id}` |
| **Roles** | `patient` |
| **Screen** | Family tab (pending requests) |

**Request body:**

```json
{
  "action": "accept"
}
```

`action` = "accept" or "decline".

---

### 8.4 Revoke guardian access

| | |
|---|---|
| **Method** | `DELETE` |
| **Path** | `/guardian/links/{link_id}` |
| **Roles** | `patient` |
| **Screen** | Family tab |

Sets `status = "revoked"`. Guardian loses access immediately.

---

### 8.5 List my guardians (patient)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/guardian/my-guardians` |
| **Roles** | `patient` |
| **Screen** | Family tab |

---

### 8.6 List my patients (guardian)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/guardian/my-patients` |
| **Roles** | `guardian` |
| **Screen** | Guardian dashboard |

---

### 8.7 Get patient status (guardian view)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/guardian/patients/{patient_id}/status` |
| **Roles** | `guardian` |
| **Screen** | Guardian dashboard |

**Authorization:** Checks that an active guardian_link exists between the caller and the patient.

**Response (200):**

```json
{
  "patient_name": "Rahela Begum",
  "today": {
    "adherence_status": "yellow",
    "adherence_pct": 75,
    "total_doses": 4,
    "taken_doses": 3,
    "missed_doses": 1,
    "pending_doses": 0,
    "doses": [
      {
        "medicine_name": "Metformin",
        "dose": "500mg",
        "scheduled_time": "08:00",
        "status": "taken",
        "taken_at": "2026-10-22T08:25:00+06:00",
        "recorded_at": "2026-10-22T08:25:05+06:00",
        "is_late": false,
        "taken_late": false,
        "recorded_after_alert": false
      }
    ],
    "latest_sugar": { "value": 180, "unit": "mg/dL", "context": "fasting", "measured_at": "..." },
    "latest_bp": { "systolic": 140, "diastolic": 90, "measured_at": "..." },
    "has_emergency": false
  },
  "weekly_adherence": [ ... ],
  "whatsapp_call_url": "https://wa.me/8801712345678"
}
```

**Dose allowlist:** Each item in `today.doses` returns ONLY `medicine_name`, `dose`, `scheduled_time`, `status`, `taken_at`, `recorded_at`, `is_late`, `taken_late`, `recorded_after_alert`.

**Privacy:** No chat content. No full medical history. Only status data.

---

### 8.8 Get patient readings (guardian view)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/guardian/patients/{patient_id}/readings` |
| **Roles** | `guardian` |
| **Screen** | Guardian dashboard (readings trend) |
| **Query params** | `?type=sugar&days=7` |

---

### 8.9 Get alert history (guardian)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/guardian/alerts` |
| **Roles** | `guardian` |
| **Screen** | Guardian alert history |
| **Query params** | `?patient_id=<uid>&limit=20&cursor=<id>` (`patient_id` required; `limit` default `20`, max `100`) |

**Authorization:** Checks that an active `guardian_link` exists between the caller and `patient_id` (`403 FORBIDDEN` otherwise).

**Response (200):** Explicit allowlist per alert type (newest first):
- Non-emergency alert items (`missed_dose`, `dose_confirmed`, `dose_taken_late`, `triage_yellow`, etc.) return ONLY: `id`, `type`, `created_at`, `text`, `patient_name`, `missed_doses`.
- `type == "emergency"` items additionally include `location` (`{ "lat": number, "lng": number }` or `null`) and `latest_reading` (`{ "value": number | string, "unit": string, "measured_at": string }` or `null`).

```json
{
  "alerts": [
    {
      "id": "alert-002",
      "type": "emergency",
      "created_at": "2026-10-22T14:00:02+06:00",
      "text": "Rahela Begum may need urgent help",
      "patient_name": "Rahela Begum",
      "missed_doses": null,
      "location": { "lat": 23.8103, "lng": 90.4125 },
      "latest_reading": { "value": 420.0, "unit": "mg/dL", "measured_at": "2026-10-22T13:55:00+06:00" }
    },
    {
      "id": "alert-001",
      "type": "missed_dose",
      "created_at": "2026-10-22T12:35:00+06:00",
      "text": "Rahela Begum missed a dose",
      "patient_name": "Rahela Begum",
      "missed_doses": [
        { "medicine_name": "Metformin", "scheduled_time": "12:00" }
      ]
    }
  ],
  "next_cursor": null
}
```

---

## 9. Notification Module

### 9.1 Update FCM token

| | |
|---|---|
| **Method** | `PUT` |
| **Path** | `/notifications/fcm-token` |
| **Roles** | `patient`, `guardian`, `doctor` |
| **Screen** | App startup |

**Request body:**

```json
{
  "token": "fcm-device-token-xyz",
  "device_id": "device-abc",
  "platform": "android"
}
```

---

### 9.2 Get notification history

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/notifications` |
| **Roles** | `patient`, `guardian`, `doctor` |
| **Screen** | Notification bell / alert history |
| **Query params** | `?limit=20&cursor=<id>` |

---

### 9.3 Mark notification as read

| | |
|---|---|
| **Method** | `PATCH` |
| **Path** | `/notifications/{alert_id}/read` |
| **Roles** | `patient`, `guardian`, `doctor` |
| **Screen** | Any notification |

---

## 10. PDF Module

### 10.1 Generate doctor summary PDF (patient)

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/pdf/doctor-summary` |
| **Roles** | `patient` only (own data; `guardian` and `doctor` receive `403 FORBIDDEN`) |
| **Screen** | Sheba AI tab, Doctor tab |
| **Rate limit** | 10 PDFs/hour/user (Firestore sliding-window counter; `429 RATE_LIMITED`) |
| **Response type** | `application/pdf` |

**Request body:**

```json
{
  "language": "bn",
  "days": 14,
  "note": "Feeling tired after lunch"
}
```

- `language` (optional): `"bn"` | `"en"` (defaults to the caller's profile language, falling back to `"bn"`).
- `days` (optional, default `14`): `7` | `14` | `30`.
- `note` (optional): trimmed string, max `500` characters (`422 VALIDATION_ERROR` otherwise).

**Response headers (both PDF endpoints):**
- `Content-Type: application/pdf`
- `Content-Disposition: attachment; filename="ShebaBondhu_Summary_<YYYY-MM-DD>.pdf"` (no patient name in the filename)
- `Cache-Control: no-store`

Generated on demand from an HTML template using WeasyPrint and the bundled Prompt 0 fonts (`Noto Sans Bengali` + `Noto Sans`, Regular & Bold). **Never stored** on disk or in cloud storage.

**PDF content (A4, at most 2 pages, no charts, English digits `0–9` and 12-hour `AM/PM` times in both `bn` and `en`):**
- Header with generated date and time (`Asia/Dhaka`).
- Patient block (`name`, `age`, `gender`, `blood_group`, `height_cm`, `weight_kg` — never email, phone, emergency contact, UID, or DOB).
- Allergies and conditions (allergies visually prominent).
- Current active medicines (`name`, `dose`, 12-hour `AM/PM` `times`, `instructions`).
- Readings for the chosen period (limit 60 reads): sugar (with unit) and blood pressure tables of latest values plus `count`, `min`, `max`, `average`, and trend `direction` from the readings module.
- Medicine adherence for the period (percent, `taken`, `missed`, `late` counts from `daily_summaries`; never reads `dose_logs`).
- "Recent alerts" (limit 10): **only** date, severity (`red`/`yellow`), and a plain label for the stored triage `reason_code`. **Never** includes chat message text, **never** includes anything from the `self_harm` category, and **never** includes guardian information.
- Optional patient note (for doctor downloads, the appointment's `reason` is printed as the patient note).
- Footer line: `"Generated from information entered by the patient. It is not a medical record or a diagnosis."` (localized in `bn`/`en`).
- Every empty section displays `"No data recorded"` (localized in `bn`/`en`).

---

### 10.2 View patient summary PDF (doctor)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/appointments/{appointment_id}/summary.pdf` |
| **Roles** | `doctor` only (must be approved & active; `patient` and `guardian` receive `403 FORBIDDEN`) |
| **Screen** | Doctor dashboard (patient summary) |
| **Rate limit** | 10 PDFs/hour/user (Firestore sliding-window counter; `429 RATE_LIMITED`) |
| **Response type** | `application/pdf` |

**Query params:**
- `language` (optional): `"bn"` | `"en"` (defaults to the doctor's profile language).
- `days` (optional, default `14`): `7` | `14` | `30`.

**Authorization (checked fresh on every request, no caching):**
- Doctor must still have `verification_status == "approved"` and `is_active == true` (`403 DOCTOR_NOT_VERIFIED`).
- Appointment must exist (`404 NOT_FOUND`) and belong to the calling doctor (`403 FORBIDDEN`).
- Appointment effective status must be **`"confirmed"`** — denied for `requested`, `rejected`, `cancelled`, `expired`, and **`completed`** (`403 APPOINTMENT_NOT_CONFIRMED`).
- Appointment `allow_summary` must be `true` (`403 SUMMARY_NOT_ALLOWED`). Turning `allow_summary` off blocks the doctor immediately.

**Behavior & audit:**
- Prints the appointment's `reason` as the patient note.
- On successful generation, writes an audit record to `summary_access_logs` (`appointment_id`, `doctor_id`, `patient_id`, `at`). Doctors cannot read `summary_access_logs`.
- Rendering runs in a thread pool behind an `asyncio.Semaphore(1)` with a 20-second timeout; logs only IDs and durations (never PDF content or health data).

**Errors (both PDF endpoints):**
- `403 FORBIDDEN` — Wrong role or appointment belongs to another doctor.
- `403 DOCTOR_NOT_VERIFIED` — Calling doctor is not approved and active.
- `403 APPOINTMENT_NOT_CONFIRMED` — Appointment effective status is not `"confirmed"` (including `completed`).
- `403 SUMMARY_NOT_ALLOWED` — `allow_summary` is `false`.
- `404 NOT_FOUND` — Appointment not found.
- `422 VALIDATION_ERROR` — Invalid `language`, `days`, or `note` > 500 characters.
- `429 RATE_LIMITED` — Exceeded 10 PDFs/hour/user (`Retry-After` header included).
- `503 PDF_BUSY` — Renderer semaphore busy or render timed out after 20 seconds.
- `503 PDF_FAILED` — WeasyPrint/Pango rendering failed.

> Guardians never have a PDF endpoint.

---

## 11. Admin Module

### 11.1 List pending doctor verifications

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/admin/doctors/pending` |
| **Roles** | `admin` |
| **Screen** | Admin web panel |

**Response (200):**

```json
{
  "doctors": [
    {
      "uid": "uid-dr-new",
      "name": "Dr. Karim",
      "specialty": "Cardiology",
      "bmdc_number": "A-12345",
      "verification_status": "pending",
      "created_at": "2026-10-22T09:00:00+06:00"
    }
  ]
}
```

---

### 11.2 Verify/reject doctor

| | |
|---|---|
| **Method** | `PATCH` |
| **Path** | `/admin/doctors/{doctor_id}/verify` |
| **Roles** | `admin` |
| **Screen** | Admin web panel |

**Request body:**

```json
{
  "action": "approve",
  "notes": "BMDC number verified"
}
```

`action` = "approve" or "reject".

**Side effects:**
- If approved: `verification_status = "approved"`, doctor becomes searchable.
- If rejected: `verification_status = "rejected"`, doctor is notified via FCM.

---

### 11.3 List all users (admin)

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/admin/users` |
| **Roles** | `admin` |
| **Screen** | Admin web panel |
| **Query params** | `?role=patient&limit=50` |

---

## 12. Emergency Module

### 12.1 Get nearest hospitals

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/emergency/hospitals` |
| **Roles** | `patient` |
| **Screen** | Emergency screen, Sheba AI (red triage) |
| **Query params** | `?lat=23.8103&lng=90.4125&limit=5` |

Returns curated hospitals sorted by distance. Opens Google Maps for directions.

**Response (200):**

```json
{
  "hospitals": [
    {
      "name": "Dhaka Medical College Hospital",
      "address": "Secretariat Rd, Dhaka",
      "phone": "+880-2-555-0001",
      "distance_km": 2.3,
      "maps_url": "https://maps.google.com/?q=23.7260,90.3975"
    }
  ]
}
```

---

### 12.2 Trigger emergency alert

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/emergency/alert` |
| **Roles** | `patient` |
| **Screen** | SOS button |

**Request body:**

```json
{
  "location": { "lat": 23.8103, "lng": 90.4125 },
  "trigger": "manual_sos"
}
```

**Side effects:**
- Sends emergency push to all connected guardians.
- Creates an alert record.

---

## 13. Internal Cron Endpoints

### 13.1 Process missed doses

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/internal/cron/missed-doses` |
| **Auth** | `X-Cron-Secret` header (not Firebase token) |
| **Trigger** | cron-job.org every 10 minutes |

**Response (200):**

```json
{
  "doses_marked_missed": 3,
  "patients_alerted": 2,
  "alerts_failed": 0,
  "skipped_no_guardians": 0,
  "prealerts_sent": 1
}
```

**Logic:**
1. **Patient pre-alert nudge (runs before the missed-dose step):**
   - Skipped when `MISSED_GRACE_MINUTES < 2 * PRE_ALERT_MINUTES` (or `PRE_ALERT_MINUTES <= 0`).
   - Collection-group query on `dose_logs`: `status == "pending" AND scheduled_at >= now - MISSED_GRACE_MINUTES AND scheduled_at < now - (MISSED_GRACE_MINUTES - PRE_ALERT_MINUTES)`.
   - For each matching dose, re-read in a transaction; if still `pending`, `prealert_sent_at` and `missed_alert_sent_at` are unset, and within the grace window, set `prealert_sent_at = now`.
   - Send one generic push to the patient (`type: "dose_prealert"`, `data: { "type": "dose_prealert", "dose_log_id": "<id>" }`, body: `"Did you take your medicine? If it is not marked in about 10 minutes, your guardian will be told."`). Patients without FCM tokens are skipped silently. Increments `prealerts_sent` when push succeeds.
2. **Missed-dose detection:** Collection-group query on `dose_logs`: `where status == "pending" AND scheduled_at < now - MISSED_GRACE_MINUTES`.
3. For each overdue result: re-read in a transaction and mark dose_log as `"missed"` (appending `{ status: "missed", at, by: "cron" }` to `status_history`), updating the parent user's `daily_summaries/{today}`.
4. Group newly missed doses that do not already have `missed_alert_sent_at` by patient, send one generic guardian alert per patient, and stamp `missed_alert_sent_at` on those doses when alerted. Never send a second missed alert for a dose that already has `missed_alert_sent_at`.

> **Required index:** Collection-group composite index on `dose_logs` with fields `status` ASC + `scheduled_at` ASC. This must be deployed to Firestore before the cron can run.

**Errors:**
- `403 FORBIDDEN` — Invalid or missing cron secret.

---

### 13.2 Generate daily dose logs

| | |
|---|---|
| **Method** | `POST` |
| **Path** | `/internal/cron/generate-doses` |
| **Auth** | `X-Cron-Secret` header |
| **Trigger** | cron-job.org daily at midnight (00:00 +06:00) |

Creates today's dose_log entries for all active patients based on their medicine schedules. Dose log IDs are deterministic (`{date}_{time}_{medicine_id}`), so re-running this endpoint is idempotent — existing dose_logs are not overwritten.

> **Note:** Doses are also generated lazily by `GET /medicines/doses/today` when a patient opens the app, so the cron serves as a safety net ensuring dose_logs exist for the missed-dose cron to query.

**Response (200):**

```json
{
  "users_processed": 5,
  "doses_created": 24,
  "run_at": "2026-10-22T00:00:05+06:00"
}
```

---

### 13.3 Health check

| | |
|---|---|
| **Method** | `GET` |
| **Path** | `/health` |
| **Auth** | `[public]` — no auth required |

**Response (200):**

```json
{
  "status": "ok",
  "version": "1.0.0",
  "firestore": "connected",
  "timestamp": "2026-10-22T08:00:00+06:00"
}
```

Used by Render health checks and uptime monitoring.

---

## Endpoint Summary Table

| # | Method | Path | Roles | Module |
|---|--------|------|-------|--------|
| 1 | POST | `/auth/register` | any authed (token only) | Auth |
| 2 | GET | `/me` | any authed (token only) | Profile |
| 3 | PATCH | `/me` | patient, guardian, doctor | Profile |
| 4 | DELETE | `/me` | patient, guardian, doctor | Profile |
| 5 | POST | `/me/consent` | all roles | Profile |
| 6 | GET | `/medicines` | patient | Medicine |
| 7 | POST | `/medicines` | patient | Medicine |
| 8 | PATCH | `/medicines/{id}` | patient | Medicine |
| 9 | DELETE | `/medicines/{id}` | patient | Medicine |
| 10 | GET | `/medicines/doses/today` | patient | Medicine |
| 11 | POST | `/medicines/doses` | patient | Medicine |
| 12 | POST | `/medicines/doses/{dose_log_id}/undo` | patient | Medicine |
| 13 | GET | `/medicines/adherence` | patient | Medicine |
| 14 | POST | `/readings` | patient | Reading |
| 15 | GET | `/readings` | patient | Reading |
| 16 | POST | `/chat/messages` | patient | Chat |
| 17 | GET | `/chat/sessions` | patient | Chat |
| 18 | GET | `/chat/sessions/{id}/messages` | patient | Chat |
| 19 | POST | `/chat/actions/{id}/confirm` | patient | Chat |
| 20 | POST | `/chat/actions/{id}/cancel` | patient | Chat |
| 21 | GET | `/doctors/search` | patient, guardian, doctor | Doctor |
| 22 | GET | `/doctors/{id}` | patient, guardian, doctor | Doctor |
| 23 | PATCH | `/doctors/me` | doctor | Doctor |
| 24 | GET | `/doctors/suggestions` | patient | Doctor |
| 25 | POST | `/appointments` | patient | Appointment |
| 26 | GET | `/appointments` | patient, doctor | Appointment |
| 27 | GET | `/appointments/{id}` | patient, doctor | Appointment |
| 28 | POST | `/appointments/{id}/confirm` | doctor | Appointment |
| 29 | POST | `/appointments/{id}/reject` | doctor | Appointment |
| 30 | POST | `/appointments/{id}/cancel` | patient, doctor | Appointment |
| 31 | POST | `/appointments/{id}/complete` | doctor | Appointment |
| 32 | PATCH | `/appointments/{id}/summary-permission` | patient | Appointment |
| 33 | POST | `/appointments/{id}/prescription` | doctor | Appointment |
| 34 | POST | `/appointments/{id}/prescription/confirm` | patient | Appointment |
| 35 | POST | `/guardian/invite-code` | patient | Guardian |
| 36 | POST | `/guardian/connect` | guardian | Guardian |
| 37 | PATCH | `/guardian/links/{id}` | patient | Guardian |
| 38 | DELETE | `/guardian/links/{id}` | patient | Guardian |
| 34 | GET | `/guardian/my-guardians` | patient | Guardian |
| 35 | GET | `/guardian/my-patients` | guardian | Guardian |
| 36 | GET | `/guardian/patients/{id}/status` | guardian | Guardian |
| 37 | GET | `/guardian/patients/{id}/readings` | guardian | Guardian |
| 38 | GET | `/guardian/alerts` | guardian | Guardian |
| 39 | PUT | `/notifications/fcm-token` | all roles | Notification |
| 40 | GET | `/notifications` | all roles | Notification |
| 41 | PATCH | `/notifications/{id}/read` | all roles | Notification |
| 42 | POST | `/pdf/doctor-summary` | patient | PDF |
| 43 | GET | `/appointments/{id}/summary.pdf` | doctor | PDF |
| 44 | GET | `/admin/doctors/pending` | admin | Admin |
| 45 | PATCH | `/admin/doctors/{id}/verify` | admin | Admin |
| 46 | GET | `/admin/users` | admin | Admin |
| 47 | GET | `/emergency/hospitals` | patient | Emergency |
| 48 | POST | `/emergency/alert` | patient | Emergency |
| 49 | POST | `/internal/cron/missed-doses` | cron | Cron |
| 50 | POST | `/internal/cron/generate-doses` | cron | Cron |
| 51 | GET | `/health` | public | Health |

**Total: 51 endpoints**
