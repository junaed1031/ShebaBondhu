# ShebaBondhu: Firestore Schema

Version 1.0 | 22 October 2026

---

## Design Principles

1. **Backend-only access.** Firestore security rules deny all client reads/writes. Only the FastAPI service account accesses Firestore.
2. **Document-oriented.** Data is structured to minimize reads per screen. Denormalized summaries avoid expensive aggregation queries.
3. **Subcollections for owned data.** Medicines, readings, and dose logs live under the patient's user document to enforce ownership naturally.
4. **Repository layer.** All Firestore access goes through repository classes, so a future migration to PostgreSQL touches only that layer.

---

## 1. Collections Overview

```
firestore-root/
├── users/                          # All user profiles (patient, guardian, doctor, admin)
│   └── {user_id}/
│       ├── medicines/              # Patient's medicines (subcollection)
│       │   └── {medicine_id}
│       ├── dose_logs/              # Individual dose events (subcollection)
│       │   └── {dose_log_id}       # Deterministic ID: {date}_{time}_{medicine_id}
│       ├── readings/               # Sugar and BP readings (subcollection)
│       │   └── {reading_id}
│       ├── chat_sessions/          # AI chat sessions (subcollection)
│       │   └── {session_id}/
│       │       └── messages/       # Chat messages (sub-subcollection)
│       │           └── {message_id}
│       ├── pending_actions/        # Staged write tool confirmations (subcollection)
│       │   └── {action_id}
│       ├── daily_summaries/        # Denormalized daily adherence + readings (subcollection)
│       │   └── {date}              # doc ID = "2026-10-22"
│       └── usage/                  # Per-user daily usage counters (subcollection)
│           └── {date}              # doc ID = "2026-10-22"
│
├── guardian_links/                  # Guardian ↔ Patient connections
│   └── {link_id}
│
├── appointments/                   # Appointment requests and bookings
│   └── {appointment_id}
│
├── prescriptions/                  # Doctor-shared medicine lists (Slice 5.2 Part 2)
│   └── {prescription_id}
│
├── summary_access_logs/            # Audit logs of doctor PDF summary downloads (Slice 5.3 Part 1)
│   └── {log_id}
│
├── alerts/                         # Notification history (all types)
│   └── {alert_id}
│
├── invite_codes/                   # Active invite codes for guardian connection
│   └── {code}                      # Random 8-char alphanumeric code
│
├── fcm_tokens/                     # FCM device tokens for push notifications
│   └── {user_id}
│
└── hospitals/                      # (Optional) Curated hospital list
    └── {hospital_id}              # May be a static JSON asset instead
```

---

## 2. Collection Details

### 2.1 `users/{user_id}`

The user document stores identity, role, and profile. The `user_id` is the Firebase Auth UID.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `uid` | string | ✓ | Firebase Auth UID (same as doc ID) |
| `email` | string | ✓ | Email address |
| `name` | string | ✓ | Display name |
| `name_lower` | string | | Lower-case `name` maintained on write for prefix search & ordering |
| `date_of_birth` | timestamp | ✓ | Date of birth |
| `gender` | string | ✓ | "male" / "female" / "other" |
| `role` | string | ✓ | "patient" / "guardian" / "doctor" / "admin" |
| `language` | string | ✓ | "bn" / "en" |
| `phone` | string | | Phone number (used for wa.me link) |
| `consent_given` | boolean | ✓ | Data usage consent |
| `consent_given_at` | timestamp | | When consent was given |
| `created_at` | timestamp | ✓ | Account creation time |
| `updated_at` | timestamp | ✓ | Last profile update |
| `is_active` | boolean | ✓ | Account active status |
| **Patient-only fields** |
| `conditions` | array\<string\> | | Known conditions: ["diabetes", "hypertension", ...] |
| `allergies` | array\<string\> | | Known allergies |
| `blood_group` | string | | Blood group (e.g., "B+") |
| `height_cm` | number | | Height in cm |
| `weight_kg` | number | | Weight in kg |
| `emergency_contact` | string | | Emergency contact phone number |
| **Guardian-only fields** |
| `whatsapp_number` | string | | WhatsApp number for wa.me link |
| **Doctor-only fields** |
| `specialty` | string | | Canonical specialty `id` from `backend/app/data/specialties.json` |
| `specialty_other` | string | | Free-text specialty (required 1–100 chars when `specialty == "other"`) |
| `bmdc_number` | string | | BMDC registration number (primary verification method) |
| `verification_status` | string | | "pending" / "approved" / "rejected" |
| `verified_at` | timestamp | | When admin approved |
| `verified_by` | string | | Admin UID who approved |
| `city` | string | | City for doctor search |
| `area` | string | | Area/locality for doctor search |
| `chamber_address` | string | | Chamber or hospital address |
| `consultation_fee` | string | | Fee info (text, no payment processing) |

**Example document:**

```json
{
  "uid": "firebase-uid-abc123",
  "email": "rahela@example.com",
  "name": "Rahela Begum",
  "date_of_birth": "1964-03-15T00:00:00Z",
  "gender": "female",
  "role": "patient",
  "language": "bn",
  "phone": "+8801712345678",
  "consent_given": true,
  "consent_given_at": "2026-10-20T10:00:00Z",
  "created_at": "2026-10-20T10:00:00Z",
  "updated_at": "2026-10-20T10:05:00Z",
  "is_active": true,
  "conditions": ["diabetes", "hypertension"],
  "allergies": ["penicillin"],
  "blood_group": "B+",
  "height_cm": 155,
  "weight_kg": 65,
  "emergency_contact": "+8801798765432"
}
```

---

### 2.2 `users/{user_id}/medicines/{medicine_id}`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated doc ID |
| `name` | string | ✓ | Medicine name |
| `dose` | string | ✓ | Dosage (e.g., "500mg") |
| `frequency` | string | ✓ | "once" / "twice" / "thrice" / "custom" |
| `times` | array\<string\> | ✓ | Scheduled times: ["08:00", "20:00"] |
| `instructions` | string | | "After meals", "Before sleep", etc. |
| `prescribed_by` | string | | Doctor name or "self" |
| `start_date` | timestamp | ✓ | When to start |
| `end_date` | timestamp | | When to stop (null = ongoing) |
| `is_active` | boolean | ✓ | Currently active |
| `created_at` | timestamp | ✓ | |
| `updated_at` | timestamp | ✓ | |

**Example:**

```json
{
  "id": "med-001",
  "name": "Metformin",
  "dose": "500mg",
  "frequency": "twice",
  "times": ["08:00", "20:00"],
  "instructions": "After meals",
  "prescribed_by": "Dr. Nasrin",
  "start_date": "2026-10-01T00:00:00Z",
  "end_date": null,
  "is_active": true,
  "created_at": "2026-10-01T00:00:00Z",
  "updated_at": "2026-10-01T00:00:00Z"
}
```

---

### 2.3 `users/{user_id}/dose_logs/{dose_log_id}`

One document per scheduled dose instance per day. **Doc ID is deterministic:** `{date}_{time}_{medicine_id}` (e.g., `20261022_0800_med-001`). This makes dose generation idempotent and allows lazy creation.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Deterministic: `{date}_{time}_{medicine_id}` |
| `medicine_id` | string | ✓ | Reference to medicine doc |
| `medicine_name` | string | ✓ | Denormalized for quick display |
| `scheduled_date` | string | ✓ | "2026-10-22" (partition key) |
| `scheduled_time` | string | ✓ | "08:00" |
| `scheduled_at` | timestamp | ✓ | Full datetime for queries |
| `status` | string | ✓ | "pending" / "taken" / "missed" / "skipped" |
| `taken_at` | timestamp | | Time the patient says they took the dose |
| `recorded_at` | timestamp | | Server time when the taken dose was recorded |
| `is_late` | boolean | | `true` if `taken_at > scheduled_at + MISSED_GRACE_MINUTES` (time-based only) |
| `taken_late` | boolean | | Alias kept in sync with `is_late` for backwards compatibility |
| `recorded_after_alert` | boolean | | `true` if a `missed_dose` alert had already been sent when recorded |
| `marked_missed_at` | timestamp | | When cron marked as missed |
| `missed_alert_sent_at` | timestamp | | When cron sent a `missed_dose` alert for this dose |
| `prealert_sent_at` | timestamp | | When cron sent a `dose_prealert` nudge push to the patient |
| `undo_count` | number | | Number of times the patient undid this taken dose (max 3) |
| `status_history` | array\<map\> | | Transition audit trail `[{ status, at, by }]`, capped at 10 entries |
| `created_at` | timestamp | ✓ | |

**Example:**

```json
{
  "id": "20261022_0800_med-001",
  "medicine_id": "med-001",
  "medicine_name": "Metformin",
  "scheduled_date": "2026-10-22",
  "scheduled_time": "08:00",
  "scheduled_at": "2026-10-22T08:00:00+06:00",
  "status": "taken",
  "taken_at": "2026-10-22T08:25:00+06:00",
  "recorded_at": "2026-10-22T08:25:05+06:00",
  "is_late": false,
  "taken_late": false,
  "recorded_after_alert": false,
  "marked_missed_at": null,
  "missed_alert_sent_at": null,
  "prealert_sent_at": null,
  "undo_count": 0,
  "status_history": [
    { "status": "taken", "at": "2026-10-22T08:25:05+06:00", "by": "patient" }
  ],
  "created_at": "2026-10-22T00:00:00+06:00"
}
```

---

### 2.4 `users/{user_id}/readings/{reading_id}`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated (`read-...`) |
| `type` | string | ✓ | `"sugar"` / `"bp"` |
| `value` | number | | Sugar only (as entered): `20–600` (`mg/dL`) or `1.1–33.3` (`mmol/L`); `null` for `"bp"` |
| `unit` | string | ✓ | `"mg/dL"` or `"mmol/L"` for sugar; `"mmHg"` for bp |
| `systolic` | number | | BP only: systolic (`60–300`); `null` for `"sugar"` |
| `diastolic` | number | | BP only: diastolic (`30–200`, `systolic > diastolic`); `null` for `"sugar"` |
| `context` | string | | `"fasting"` / `"after_meal"` / `"random"` (sugar only) |
| `measured_at` | timestamp | ✓ | When the reading was measured (`ISO 8601` in `Asia/Dhaka`) |
| `notes` | string | | Optional user note |
| `created_at` | timestamp | ✓ | Server creation timestamp |

**Example (sugar in mg/dL):**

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
  "created_at": "2026-10-22T07:05:00+06:00"
}
```

**Example (sugar in mmol/L):**

```json
{
  "id": "read-002",
  "type": "sugar",
  "value": 10.0,
  "unit": "mmol/L",
  "systolic": null,
  "diastolic": null,
  "context": "after_meal",
  "measured_at": "2026-10-22T14:00:00+06:00",
  "notes": "",
  "created_at": "2026-10-22T14:02:00+06:00"
}
```

**Example (blood pressure):**

```json
{
  "id": "read-003",
  "type": "bp",
  "value": null,
  "unit": "mmHg",
  "systolic": 140,
  "diastolic": 90,
  "context": null,
  "measured_at": "2026-10-22T07:00:00+06:00",
  "notes": "Felt slightly dizzy",
  "created_at": "2026-10-22T07:05:00+06:00"
}
```

---

### 2.5 `users/{user_id}/chat_sessions/{session_id}`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated |
| `title` | string | | Auto-generated from first message |
| `created_at` | timestamp | ✓ | |
| `updated_at` | timestamp | ✓ | Last message time |
| `is_active` | boolean | ✓ | |
| `last_severity` | string | | Latest triage severity in this session |
| `message_count` | number | ✓ | Total messages (denormalized) |
| `last_doctor_ids` | array\<string\> | | Doctor IDs from the most recent `search_doctors` tool call in this session |
| `last_doctor_results` | array\<map\> | | Compact doctor cards from the most recent `search_doctors` tool call in this session |

### 2.6 `users/{user_id}/chat_sessions/{session_id}/messages/{message_id}`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated |
| `role` | string | ✓ | "user" / "assistant" |
| `content` | string | ✓ | Message text |
| `language` | string | ✓ | "bn" / "en" |
| `severity` | string | | "green" / "yellow" / "red" (assistant messages only) |
| `metadata` | map | | Agent output metadata (e.g., doctor suggestions) |
| `created_at` | timestamp | ✓ | |

**Example:**

```json
{
  "id": "msg-001",
  "role": "user",
  "content": "আমার মাথা ঘুরছে, সুগার ৩২০",
  "language": "bn",
  "severity": null,
  "metadata": {},
  "created_at": "2026-10-22T14:00:00+06:00"
}
```

---

### 2.7 `users/{user_id}/daily_summaries/{date}`

**Denormalized summary for the dashboard and guardian view.** Updated on every dose log change and reading entry. Avoids querying all dose_logs and readings per dashboard load.

Doc ID is the date string: `"2026-10-22"`.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `date` | string | ✓ | "2026-10-22" |
| `total_doses` | number | ✓ | Total scheduled doses today |
| `taken_doses` | number | ✓ | Doses marked taken |
| `missed_doses` | number | ✓ | Doses marked missed |
| `pending_doses` | number | ✓ | Doses still pending |
| `due_doses` | number | ✓ | Doses already due: taken + missed + overdue pending |
| `late_count` | number | ✓ | Informational count of taken doses with `is_late == true` |
| `adherence_pct` | number | ✓ | (taken / due) * 100. If `due == 0`, value is 100. |
| `adherence_status` | string | ✓ | "green" / "yellow" / "red" |
| `latest_sugar` | map | | `{ value, unit, context, measured_at }` |
| `latest_bp` | map | | `{ systolic, diastolic, measured_at }` |
| `has_emergency` | boolean | ✓ | Any RED alert today |
| `updated_at` | timestamp | ✓ | |

**Adherence status logic:**
- Computed only over doses already due (taken + missed + overdue pending where `scheduled_time + MISSED_GRACE_MINUTES < now`).
- A `taken` dose counts as taken whether `is_late` is true or false (`is_late` and `late_count` are informational).
- If nothing is due yet (e.g., early morning), status is **green** and `adherence_pct = 100` (or `null` when `due == 0`).
- **green**: adherence ≥ 80%
- **yellow**: adherence 50–79%
- **red**: adherence < 50% OR missed ≥ 2 doses

**Example:**

```json
{
  "date": "2026-10-22",
  "total_doses": 4,
  "taken_doses": 3,
  "missed_doses": 1,
  "pending_doses": 0,
  "due_doses": 4,
  "late_count": 1,
  "adherence_pct": 75,
  "adherence_status": "yellow",
  "latest_sugar": { "value": 180, "unit": "mg/dL", "context": "fasting", "measured_at": "2026-10-22T07:00:00+06:00" },
  "latest_bp": { "systolic": 140, "diastolic": 90, "measured_at": "2026-10-22T07:00:00+06:00" },
  "has_emergency": false,
  "updated_at": "2026-10-22T20:15:00+06:00"
}
```

---

### 2.8 `guardian_links/{link_id}`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated |
| `guardian_id` | string | ✓ | Guardian's user UID |
| `patient_id` | string | ✓ | Patient's user UID |
| `guardian_name` | string | ✓ | Denormalized |
| `patient_name` | string | ✓ | Denormalized |
| `status` | string | ✓ | "pending" / "active" / "revoked" |
| `requested_at` | timestamp | ✓ | |
| `accepted_at` | timestamp | | |
| `revoked_at` | timestamp | | |

**Example:**

```json
{
  "id": "link-001",
  "guardian_id": "uid-sajid",
  "patient_id": "uid-rahela",
  "guardian_name": "Sajid",
  "patient_name": "Rahela Begum",
  "status": "active",
  "requested_at": "2026-10-20T12:00:00+06:00",
  "accepted_at": "2026-10-20T12:05:00+06:00",
  "revoked_at": null
}
```

---

### 2.9 `appointments/{appointment_id}`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated (`appt-...`) |
| `patient_id` | string | ✓ | Patient UID |
| `doctor_id` | string | ✓ | Doctor UID |
| `patient_name` | string | ✓ | Denormalized patient display name |
| `doctor_name` | string | ✓ | Denormalized doctor display name |
| `specialty` | string | | Denormalized doctor specialty ID |
| `specialty_other` | string | | Denormalized custom specialty when `specialty == "other"` |
| `status` | string | ✓ | `"requested"` / `"confirmed"` / `"rejected"` / `"cancelled"` / `"completed"` (`"expired"` is computed on read when `status == "requested"` and `preferred_date < today` in `Asia/Dhaka`) |
| `preferred_date` | string | ✓ | Preferred appointment date (`"YYYY-MM-DD"`, `Asia/Dhaka`, today..today+60 days) |
| `preferred_time` | string | | Optional time window (`"morning"` / `"afternoon"` / `"evening"`) or exact `"HH:MM"` |
| `scheduled_at` | timestamp | | Confirmed ISO 8601 datetime (`+06:00`), set when doctor confirms |
| `reason` | string | ✓ | Patient's appointment reason (max 300 characters) |
| `allow_summary` | boolean | ✓ | Patient permits doctor to view health summary PDF (default `false`) |
| `status_reason` | string | | Optional reason provided on `reject` or `cancel` |
| `cancelled_by` | string | | `"patient"` or `"doctor"` when `status == "cancelled"` |
| `confirmed_at` | timestamp | | When doctor confirmed |
| `rejected_at` | timestamp | | When doctor rejected |
| `cancelled_at` | timestamp | | When patient or doctor cancelled |
| `completed_at` | timestamp | | When doctor marked completed |
| `status_history` | array\<map\> | ✓ | Transition audit trail `[{ status, at, by }]`, capped at 10 entries |
| `created_at` | timestamp | ✓ | |
| `updated_at` | timestamp | ✓ | |

---

### 2.10 `alerts/{alert_id}`

Notification/alert history for auditing and the guardian's alert history screen.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated |
| `type` | string | ✓ | "missed_dose" / "dose_confirmed" / "dose_taken_late" / "emergency" / "triage_yellow" / "appointment" / "guardian_invite" / "prescription" |
| `severity` | string | | "info" / "warning" / "critical" |
| `sender_id` | string | ✓ | User or system that triggered |
| `recipient_id` | string | ✓ | Target user |
| `patient_id` | string | | Relevant patient (for guardian alerts) |
| `title` | string | ✓ | Notification title |
| `body` | string | ✓ | Notification body |
| `data` | map | | Extra data (e.g., reading value, location) |
| `channel` | string | ✓ | "fcm" / "whatsapp" / "local" |
| `delivered` | boolean | ✓ | Whether delivery succeeded |
| `read` | boolean | ✓ | Whether recipient opened it |
| `resolution_status` | string | | Optional resolution state on `missed_dose` alerts (`"dose_confirmed"` / `"dose_taken_late"`) |
| `resolved_at` | timestamp | | When the missed dose was later recorded |
| `followup_alert_id` | string | | Follow-up alert ID linked to the resolved `missed_dose` alert |
| `created_at` | timestamp | ✓ | |

---

### 2.11 `invite_codes/{code}`

Short-lived invite codes for guardian connection.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `code` | string | ✓ | Random 8-char alphanumeric code (doc ID) |
| `patient_id` | string | ✓ | Patient who created it |
| `patient_name` | string | ✓ | Denormalized |
| `expires_at` | timestamp | ✓ | Code expiry (e.g., 48 hours) |
| `used` | boolean | ✓ | Whether it's been used |
| `used_by` | string | | Guardian UID who used it |
| `created_at` | timestamp | ✓ | |

---

### 2.13 `users/{user_id}/usage/{date}`

Per-user daily usage counters. Doc ID is the date string (e.g., `"2026-10-22"`).

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `date` | string | ✓ | "2026-10-22" |
| `chat_messages` | number | ✓ | Number of chat messages sent today |
| `updated_at` | timestamp | ✓ | |

For PDF rate limiting (max 10 PDFs/hour/user), a sibling document `users/{user_id}/usage/pdf_rate_limit` stores a sliding 1-hour window of generation timestamps:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `user_id` | string | ✓ | User UID |
| `timestamps` | array\<string\> | ✓ | ISO 8601 `Asia/Dhaka` timestamps of PDF generations within the last hour |
| `updated_at` | timestamp | ✓ | |

---

### 2.12 `fcm_tokens/{user_id}`

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `user_id` | string | ✓ | User UID (doc ID) |
| `tokens` | array\<map\> | ✓ | `[{ token, device_id, platform, updated_at }]` |
| `updated_at` | timestamp | ✓ | |

---

### 2.14 `users/{user_id}/pending_actions/{action_id}`

Staged write actions proposed by the agent runtime (Slice 4.4). Write tools never execute directly; they validate arguments and store a pending action document for explicit user confirmation. At most **one** `pending` action exists per `session_id` at a time (a new proposal cancels any older `pending` action in that session).

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated action ID |
| `tool` | string | ✓ | Registered write tool name (e.g., `"add_medicine"`, `"record_reading"`) |
| `args` | map | ✓ | Validated Pydantic arguments for the primary/single item (or batch metadata) |
| `items` | array\<map\> | ✓ | List of 1–5 validated tool items staged as ONE pending action |
| `card` | map | ✓ | Localized confirmation card `{ title, fields: [{ label, value }], warnings: [string] }` |
| `status` | string | ✓ | `"pending"` / `"confirmed"` / `"cancelled"` / `"expired"` / `"failed"` |
| `session_id` | string | ✓ | Owning `chat_sessions/{session_id}` ID |
| `created_at` | timestamp | ✓ | When the action was staged |
| `expires_at` | timestamp | ✓ | `created_at + 10 minutes` |
| `result` | map | | Result summary returned when confirmed (stored for idempotent replay) |
| `confirmed_at` | timestamp | | When the user confirmed and execution completed |

**Example document:**

```json
{
  "id": "act-001",
  "tool": "add_medicine",
  "args": {
    "name": "Metformin",
    "dose": "500mg",
    "frequency": "twice",
    "times": ["08:00", "21:00"],
    "instructions": "After meals"
  },
  "items": [
    {
      "tool": "add_medicine",
      "args": {
        "name": "Metformin",
        "dose": "500mg",
        "frequency": "twice",
        "times": ["08:00", "21:00"],
        "instructions": "After meals"
      }
    }
  ],
  "card": {
    "title": "Add Medicine",
    "fields": [
      { "label": "Name", "value": "Metformin" },
      { "label": "Dose", "value": "500mg" },
      { "label": "Times", "value": "08:00 (suggested time), 21:00 (suggested time)" }
    ],
    "warnings": []
  },
  "status": "pending",
  "session_id": "session-001",
  "created_at": "2026-10-22T14:00:00+06:00",
  "expires_at": "2026-10-22T14:10:00+06:00",
  "result": null,
  "confirmed_at": null
}
```

---

### 2.15 `prescriptions/{prescription_id}`

Text-only medicine lists shared by a doctor for a confirmed or completed appointment. Patients review interactions and confirm to add selected items to `users/{patient_id}/medicines`.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated (`rx-...`) |
| `appointment_id` | string | ✓ | Owning `appointments/{id}` reference |
| `patient_id` | string | ✓ | Patient UID |
| `doctor_id` | string | ✓ | Doctor UID |
| `doctor_name` | string | ✓ | Denormalized doctor display name |
| `patient_name` | string | ✓ | Denormalized patient display name |
| `appointment_date` | string | ✓ | `"YYYY-MM-DD"` in `Asia/Dhaka` |
| `items` | array\<map\> | ✓ | 1–10 items: `{ id, medicine_name, dose_text, times, frequency_note, resolved_times, instructions, duration_days, end_date }` |
| `doctor_note` | string | | Optional doctor note (max 500 chars) |
| `status` | string | ✓ | `"sent"` / `"confirmed"` / `"declined"` |
| `selected_item_ids` | array\<string\> | | Selected item IDs recorded on confirmation |
| `confirm_result` | map | | Stored confirmation result (`added`, `skipped`, etc.) for idempotent replay |
| `confirmed_at` | timestamp | | When patient confirmed |
| `declined_at` | timestamp | | When patient declined |
| `created_at` | timestamp | ✓ | |
| `updated_at` | timestamp | ✓ | |

---

### 2.16 `summary_access_logs/{log_id}`

Audit log created each time a doctor downloads a patient's summary PDF (`GET /appointments/{id}/summary.pdf`). Doctors cannot read this collection. Patients see only the latest `at` timestamp as `summary_last_viewed_at` on `GET /appointments/{id}`.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | ✓ | Auto-generated (`sal-...`) |
| `appointment_id` | string | ✓ | Owning `appointments/{id}` reference |
| `doctor_id` | string | ✓ | Doctor UID who downloaded the PDF |
| `patient_id` | string | ✓ | Patient UID whose summary was generated |
| `at` | timestamp | ✓ | ISO 8601 `Asia/Dhaka` download timestamp |

---

## 3. Required Indexes

Firestore automatically indexes each field for single-field equality/range/sort queries. All **13** composite and collection-group indexes below are checked into `firestore.indexes.json` at the repo root (with `"fieldOverrides": []`, as no single-field exemptions are required):

| Collection / Group | Query Scope | Fields | Kind | Query purpose (Repository method) |
|--------------------|-------------|--------|------|-----------------------------------|
| `dose_logs` | `COLLECTION_GROUP` | `status` ASC, `scheduled_at` ASC | Required collection group | Cron: pre-alert & overdue pending doses (`MedicineRepository.query_prealert_pending_doses`, `MedicineRepository.query_overdue_pending_doses`) |
| `users/{uid}/readings` (`readings`) | `COLLECTION` | `type` ASC, `measured_at` DESC | Required composite | Patient readings filtered by type (`ReadingRepository.list_readings`) |
| `appointments` | `COLLECTION` | `patient_id` ASC, `created_at` DESC | Required composite | Patient's unfiltered appointment list (`AppointmentRepository.list_for_user`) |
| `appointments` | `COLLECTION` | `doctor_id` ASC, `created_at` DESC | Required composite | Doctor's unfiltered appointment list (`AppointmentRepository.list_for_user`) |
| `appointments` | `COLLECTION` | `patient_id` ASC, `status` ASC, `created_at` DESC | Required composite | Patient's filtered appointment list (`AppointmentRepository.list_for_user`) |
| `appointments` | `COLLECTION` | `doctor_id` ASC, `status` ASC, `created_at` DESC | Required composite | Doctor's filtered appointment list (`AppointmentRepository.list_for_user`) |
| `prescriptions` | `COLLECTION` | `patient_id` ASC, `created_at` DESC | Required composite | Patient's unfiltered prescription list (`PrescriptionRepository.list_for_user`) |
| `prescriptions` | `COLLECTION` | `doctor_id` ASC, `created_at` DESC | Required composite | Doctor's unfiltered prescription list (`PrescriptionRepository.list_for_user`) |
| `prescriptions` | `COLLECTION` | `patient_id` ASC, `status` ASC, `created_at` DESC | Required composite | Patient's filtered prescription list (`PrescriptionRepository.list_for_user`) |
| `prescriptions` | `COLLECTION` | `doctor_id` ASC, `status` ASC, `created_at` DESC | Required composite | Doctor's filtered prescription list (`PrescriptionRepository.list_for_user`) |
| `users/{uid}/pending_actions` (`pending_actions`) | `COLLECTION` | `session_id` ASC, `status` ASC | Recommended multi-equality | Active pending action lookup/cancel in a session (`ChatRepository.create_pending_action`, `ChatRepository.get_active_pending_action`) |
| `users` | `COLLECTION` | `role` ASC, `verification_status` ASC, `is_active` ASC | Recommended multi-equality | Active approved doctor search (`DoctorRepository.search_approved_doctors`) |
| `invite_codes` | `COLLECTION` | `patient_id` ASC, `used` ASC | Recommended multi-equality | Invalidate unused invite codes (`GuardianRepository.invalidate_patient_codes`) |

**Notes:**
- Single-field queries (such as `medicines` by `is_active`, `dose_logs` by `scheduled_date`, `readings` unfiltered by `measured_at`, `guardian_links` by `guardian_id` or `patient_id`, `alerts` by `patient_id`, and `users` by `role == "patient"`) use Firestore's automatic single-field indexes and must **not** be added to `firestore.indexes.json`.
- `fieldOverrides` is `[]` (no single-field exemptions are required).
- Future slices (e.g., Admin Slice 7.2, Notifications Slice 8.1) will add their composite indexes here and in `firestore.indexes.json` when implemented.
- Firestore allows up to 200 composite indexes per database; 13 is well within limits.

---

## 4. Access Patterns per Screen

### Patient screens

| Screen | Collection(s) read | Query | Estimated reads |
|--------|-------------------|-------|-----------------|
| **Home dashboard** | `daily_summaries/{today}` | 1 doc by date | **1** |
| | `medicines` (active only) | where `is_active == true` | **3–6** |
| **Medicine list** | `medicines` | all for user | **3–8** |
| **Today's doses** | `dose_logs` | where `scheduled_date == today` | **3–6** |
| **Adherence (7 days)** | `daily_summaries` | last 7 docs | **7** |
| **Add reading** | — | write only | **0** |
| **Reading history** | `readings` | last 30 by type | **30** |
| **Chat (open session)** | `chat_sessions/{id}/messages` | last 50 messages | **51** |
| **Chat (session list)** | `chat_sessions` | last 10 sessions | **10** |
| **Doctor search** | `users` | where `role==doctor`, `specialty`, `city` | **5–20** |
| **Appointment list** | `appointments` | where `patient_id`, last 10 | **10** |
| **Family (guardians)** | `guardian_links` | where `patient_id`, `status==active` | **1–3** |
| **Profile** | `users/{uid}` | 1 doc | **1** |

### Guardian screens

| Screen | Collection(s) read | Estimated reads |
|--------|-------------------|-----------------|
| **Guardian dashboard** (per patient) | `daily_summaries/{today}` + `users/{patient}` | **2** |
| **Alert history** | `alerts` where `recipient_id` | **10–20** |
| **Patient readings** | `readings` (via API, last 7 days) | **14** |

### Doctor screens

| Screen | Collection(s) read | Estimated reads |
|--------|-------------------|-----------------|
| **Appointment requests** | `appointments` where `doctor_id`, `status==requested` | **5–10** |
| **Patient summary (PDF)** | `users/{patient}` + active `medicines` + `readings` (limit 60) + `daily_summaries` (7/14/30 docs) + recent triage alerts (limit 10, no chat text) | **~30–100** |

### Cron job

| Action | Collections | Estimated per run |
|--------|-------------|-------------------|
| **Missed-dose check** | `dose_logs` (collection group query: `status == pending, scheduled_at < cutoff`) | **1 query + N result reads** (N = number of overdue doses across all users, typically 0–10) |
| | Write: update status + daily_summary + create alert | **3 writes per missed dose** |

---

## 5. Estimated Daily Reads/Writes per User

### Assumptions
- 1 active patient with 4 medicines (6 daily doses)
- Opens app 5 times/day
- 1 guardian checking 2 times/day
- 1 chat session with 10 messages/day
- 2 readings/day
- Cron runs 144 times/day (every 10 min)

### Patient daily usage

| Action | Reads | Writes |
|--------|-------|--------|
| Open home dashboard (×5) | 5 × 7 = **35** | 0 |
| View today's doses (×3) | 3 × 6 = **18** | 0 |
| Mark doses taken (×6) | 0 | 6 dose_logs + 6 summary updates = **12** |
| Add 2 readings | 0 | 2 readings + 2 summary updates = **4** |
| Chat (10 messages) | **51** (open session) | 20 (10 user + 10 assistant msgs) + 2 session updates + 10 usage counter updates = **32** |
| View weekly adherence (×1) | **7** | 0 |
| Browse doctors (×1) | **15** | 0 |
| View appointments (×1) | **10** | 0 |
| **Patient subtotal** | **~136 reads** | **~48 writes** |

### Guardian daily usage

| Action | Reads | Writes |
|--------|-------|--------|
| View dashboard (×2) | 2 × 2 = **4** | 0 |
| View alert history (×1) | **15** | 0 |
| **Guardian subtotal** | **~19 reads** | **~0 writes** |

### Cron job daily

The missed-dose cron uses a **collection-group query** on `dose_logs` (`status == "pending" AND scheduled_at < cutoff`). This is a single query per cron run, not per user. Firestore charges 1 read per document returned plus 1 read for the query itself.

| Action | Reads | Writes |
|--------|-------|--------|
| 144 cron runs × (1 query + ~0-2 overdue docs on average) | **~432** | 0 |
| Process ~1 missed dose/day | 0 | **~3** |
| **Cron subtotal (global, not per user)** | **~432 reads** | **~3 writes** |

### Daily total per patient-guardian pair

| Metric | Count |
|--------|-------|
| **Reads** | ~155 (per user) + ~432 (cron, shared across all users) |
| **Writes** | ~48 (per user) + ~3 (cron, shared) |

### Firebase Spark Free Tier Comparison

| Resource | Spark limit/day | Our estimate | Max users before limit |
|----------|----------------|--------------------------|----------------------|
| **Reads** | 50,000 | ~155/user/day + ~432 cron (shared) | **~320 users** |
| **Writes** | 20,000 | ~48/user/day + ~3 cron | **~416 users** |
| **Storage** | 1 GB | ~2 MB per user (estimate) | **~500 users** |

> **Note:** The cron job's collection-group query cost is **not** per-user. It runs a single query that returns only the overdue dose_log documents across all users. With typical usage (most doses are taken on time), each cron run returns very few documents. This is much cheaper than the per-user-query approach described in earlier versions of this document.

---

## 6. Collection Group Index for Missed-Dose Cron

The missed-dose cron requires a **collection group index** on the `dose_logs` subcollection:

```python
# Collection group query (crosses all users' dose_logs subcollections)
db.collection_group("dose_logs")
  .where("status", "==", "pending")
  .where("scheduled_at", "<", cutoff_time)  # cutoff = now - MISSED_GRACE_MINUTES
  .order_by("scheduled_at")
  .limit(500)
```

This requires a **collection group composite index** on `dose_logs` with fields:
- `status` ASC (Ascending)
- `scheduled_at` ASC (Ascending)
- Query scope: **Collection group** (NOT Collection)

### Steps to create the index

#### Method 1: Firebase Console (UI)
1. Open the [Firebase Console](https://console.firebase.google.com).
2. Select your project (`shebabondhu-dev` or production project).
3. In the left navigation menu, go to **Build** > **Firestore Database**.
4. Click on the **Indexes** tab at the top, then click the **Composite** tab.
5. Click **Create Index** (or **Add Index**).
6. Fill in the index configuration:
   - **Collection ID:** `dose_logs`
   - **Query scope:** Select **Collection group** *(Important: do not select Collection)*
   - **Fields to index:**
     1. Field path: `status` | Query scope: Ascending
     2. Field path: `scheduled_at` | Query scope: Ascending
7. Click **Create index**.
8. Wait for the status to change from `Building` to `Enabled` (usually takes 1–3 minutes).

#### Method 2: Firebase CLI (`firestore.indexes.json`)
1. In your project's `firestore.indexes.json`, add the following index definition:
```json
{
  "indexes": [
    {
      "collectionGroup": "dose_logs",
      "queryScope": "COLLECTION_GROUP",
      "fields": [
        { "fieldPath": "status", "order": "ASCENDING" },
        { "fieldPath": "scheduled_at", "order": "ASCENDING" }
      ]
    }
  ],
  "fieldOverrides": []
}
```
2. Deploy the index using the Firebase CLI:
```bash
firebase deploy --only firestore:indexes
```

#### Missing-Index Error & Direct Link
If you execute the cron endpoint before creating the index, Firestore will return a `400 / 412 FAILED_PRECONDITION` error with a message similar to:
```
The query requires an index. You can create it here:
https://console.firebase.google.com/v1/r/project/<PROJECT_ID>/firestore/indexes?create_composite=ClVwcm9qZWN0cy88UFJPSkVDVF9JRD4vZGF0YWJhc2VzLyhkZWZhdWx0KS9jb2xsZWN0aW9uR3JvdXBzL2Rvc2VfbG9ncy9pbmRleGVzL18QARoKCgZzdGF0dXMQARoQCgxzY2hlZHVsZWRfYXQQAhoMCghfX25hbWVfXxAC
```
Clicking this link directly opens Firebase Console with `dose_logs`, `Collection group`, `status (ASC)`, and `scheduled_at (ASC)` pre-filled. Simply click **Create index** to finish setup.

### Composite Index for Filtered Readings (`GET /readings?type=...`)

Querying a patient's `readings` subcollection with `type` equality filter + `measured_at` range/descending sort (`where("type", "==", ...).where("measured_at", ">=", ...).order_by("measured_at", DESCENDING)`) requires a **collection-scoped composite index** on `readings`:

- **Collection ID:** `readings`
- **Query scope:** `Collection`
- **Fields:**
  1. `type` — `ASCENDING`
  2. `measured_at` — `DESCENDING`
  3. (`__name__` — `DESCENDING`, added automatically by Firestore)

In `firestore.indexes.json`:

```json
{
  "collectionGroup": "readings",
  "queryScope": "COLLECTION",
  "fields": [
    { "fieldPath": "type", "order": "ASCENDING" },
    { "fieldPath": "measured_at", "order": "DESCENDING" }
  ]
}
```

If queried before creating this index, Firestore returns `400 FailedPrecondition: The query requires an index.` with a direct Firebase Console creation link.

### Composite Indexes for Appointments (`GET /appointments`)

Querying the top-level `appointments` collection by `patient_id` or `doctor_id`, optionally filtered by `status`, and sorted by `created_at` DESC requires the following **collection-scoped composite indexes** on `appointments`:

1. **Patient list (all statuses):** `patient_id` (`ASCENDING`), `created_at` (`DESCENDING`)
2. **Doctor list (all statuses):** `doctor_id` (`ASCENDING`), `created_at` (`DESCENDING`)
3. **Patient list (filtered by status):** `patient_id` (`ASCENDING`), `status` (`ASCENDING`), `created_at` (`DESCENDING`)
4. **Doctor list (filtered by status):** `doctor_id` (`ASCENDING`), `status` (`ASCENDING`), `created_at` (`DESCENDING`)

In `firestore.indexes.json`:

```json
[
  {
    "collectionGroup": "appointments",
    "queryScope": "COLLECTION",
    "fields": [
      { "fieldPath": "patient_id", "order": "ASCENDING" },
      { "fieldPath": "created_at", "order": "DESCENDING" }
    ]
  },
  {
    "collectionGroup": "appointments",
    "queryScope": "COLLECTION",
    "fields": [
      { "fieldPath": "doctor_id", "order": "ASCENDING" },
      { "fieldPath": "created_at", "order": "DESCENDING" }
    ]
  },
  {
    "collectionGroup": "appointments",
    "queryScope": "COLLECTION",
    "fields": [
      { "fieldPath": "patient_id", "order": "ASCENDING" },
      { "fieldPath": "status", "order": "ASCENDING" },
      { "fieldPath": "created_at", "order": "DESCENDING" }
    ]
  },
  {
    "collectionGroup": "appointments",
    "queryScope": "COLLECTION",
    "fields": [
      { "fieldPath": "doctor_id", "order": "ASCENDING" },
      { "fieldPath": "status", "order": "ASCENDING" },
      { "fieldPath": "created_at", "order": "DESCENDING" }
    ]
  }
]
```

All 13 active composite and collection-group index definitions (including `dose_logs` collection group, `readings`, `appointments`, `prescriptions`, `pending_actions`, `users`, and `invite_codes`) are checked into the repo root at `firestore.indexes.json`, referenced by `firebase.json` (which configures only `firestore.indexes`).

#### Deploy steps (Firebase CLI)
1. From the repo root, select your Firebase project (`firebase use <PROJECT_ID>`).
2. Deploy only the indexes (never deploy test-mode security rules):
   ```bash
   firebase deploy --only firestore:indexes
   ```
3. Wait for each index status in Firebase Console (**Firestore Database > Indexes > Composite**) to transition from `Building` to `Enabled`.

#### Alternative: Firebase Console (UI)
If you prefer creating them manually, open **Build > Firestore Database > Indexes > Composite > Create Index**, set **Collection ID** to `appointments` and **Query scope** to **Collection**, and add the field pairs above (`ASCENDING` / `DESCENDING` as listed).

### Composite Indexes for Prescriptions (`GET /prescriptions`)

Querying the top-level `prescriptions` collection by `patient_id` or `doctor_id`, optionally filtered by `status`, and sorted by `created_at` DESC uses the same 4 collection-scoped composite indexes on `prescriptions`:
1. `patient_id` (`ASCENDING`), `created_at` (`DESCENDING`)
2. `doctor_id` (`ASCENDING`), `created_at` (`DESCENDING`)
3. `patient_id` (`ASCENDING`), `status` (`ASCENDING`), `created_at` (`DESCENDING`)
4. `doctor_id` (`ASCENDING`), `status` (`ASCENDING`), `created_at` (`DESCENDING`)

---

## 7. Data Retention and Cleanup

| Data | Retention | Cleanup method |
|------|-----------|----------------|
| `dose_logs` | 90 days | Cron job deletes logs older than 90 days (Phase 2) |
| `chat_sessions/messages` | 30 days of messages | Archive or delete old messages (Phase 2) |
| `pending_actions` | 30 days (expires functionally in 10 min) | Delete old resolved/expired actions (Phase 2) |
| `daily_summaries` | 90 days | Keep for trend analysis, then archive |
| `alerts` | 60 days | Auto-delete old alerts |
| `invite_codes` | Delete after 48h or on use | Cron cleanup or TTL |
| `usage` | 90 days | Delete old usage docs |
| All user data | On account deletion | Cascade delete all subcollections |

> **Note:** Firestore does not support TTL natively. Cleanup requires a scheduled job or manual deletion. For MVP, manual cleanup is acceptable.
