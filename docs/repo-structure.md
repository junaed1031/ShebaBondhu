# ShebaBondhu: Repository Structure

Version 1.0 | 22 October 2026

---

## Naming Conventions

| Element | Convention | Example |
|---------|-----------|---------|
| Python files | `snake_case` | `medicine_service.py` |
| Python classes | `PascalCase` | `MedicineService` |
| Dart files | `snake_case` | `medicine_list_screen.dart` |
| Dart classes | `PascalCase` | `MedicineListScreen` |
| API routes | `kebab-case` | `/medicine/dose-logs` |
| Firestore collections | `snake_case` | `dose_logs` |
| Environment variables | `UPPER_SNAKE_CASE` | `FIREBASE_PROJECT_ID` |
| Docker images | `kebab-case` | `shebabondhu-backend` |
| Feature folders | `snake_case` | `guardian_home` |
| Test files | `test_<module>.py` / `<name>_test.dart` | `test_medicine_service.py` |

---

## Monorepo Tree

```
ShebaBondhu/
│
├── docs/                                    # All planning and design documents
│   ├── ShebaBondhu_Project_Overview.md      # Product vision, UI, workflows
│   ├── ShebaBondhu_Tech_Stack.md            # Stack decisions, costs, gotchas
│   ├── architecture.md                      # System architecture
│   ├── repo-structure.md                    # This file
│   ├── firestore-schema.md                  # Database schema and access patterns
│   ├── api-spec.md                          # REST API specification
│   ├── build-plan.md                        # Ordered build slices
│   └── risks-and-open-questions.md          # Risk register
│
├── backend/                                 # FastAPI modular monolith
│   ├── Dockerfile                           # Production Docker image
│   ├── .dockerignore                        # Docker build context exclusions
│   ├── docker-compose.yml                   # Local dev with Firestore emulator
│   ├── requirements.txt                     # Pinned Python dependencies
│   ├── requirements-dev.txt                 # Dev/test dependencies (pytest, etc.)
│   ├── .env.example                         # Template for environment variables
│   ├── pytest.ini                           # Test configuration
│   │
│   ├── app/                                 # Application source code
│   │   ├── __init__.py
│   │   ├── main.py                          # FastAPI app factory, middleware, startup
│   │   │
│   │   ├── core/                            # Shared infrastructure
│   │   │   ├── __init__.py
│   │   │   ├── config.py                    # Pydantic Settings (env vars)
│   │   │   ├── auth.py                      # Firebase token verification dependency
│   │   │   ├── rbac.py                      # Role-based access control helpers
│   │   │   ├── middleware.py                # Logging, correlation ID, rate limiting
│   │   │   ├── exceptions.py               # Base exception hierarchy
│   │   │   ├── error_handlers.py            # FastAPI exception handlers
│   │   │   ├── firestore.py                 # Firestore client singleton
│   │   │   └── dependencies.py              # Shared FastAPI dependencies
│   │   │
│   │   ├── modules/                         # Domain modules (one per business area)
│   │   │   │
│   │   │   ├── auth/                        # Registration and login
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # POST /auth/register, POST /auth/login
│   │   │   │   ├── service.py               # Registration logic, profile creation
│   │   │   │   ├── schemas.py               # RegisterRequest, LoginResponse, etc.
│   │   │   │   └── repository.py            # User document CRUD
│   │   │   │
│   │   │   ├── profile/                     # Health profile management
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # GET/PATCH /profile, GET /me
│   │   │   │   ├── service.py               # Profile update logic
│   │   │   │   ├── schemas.py               # ProfileResponse, ProfileUpdateRequest
│   │   │   │   └── repository.py            # Profile read/write
│   │   │   │
│   │   │   ├── medicine/                    # Medicines, schedules, dose tracking
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # CRUD medicines, POST doses, GET adherence
│   │   │   │   ├── service.py               # Dose recording, adherence calculation
│   │   │   │   ├── schemas.py               # MedicineCreate, DoseLog, AdherenceSummary
│   │   │   │   └── repository.py            # Medicine + dose_log + adherence docs
│   │   │   │
│   │   │   ├── reading/                     # Sugar and blood pressure readings
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # POST readings, GET history, GET trends
│   │   │   │   ├── service.py               # Reading validation, trend calculation
│   │   │   │   ├── schemas.py               # ReadingCreate, ReadingTrend
│   │   │   │   └── repository.py            # Readings subcollection CRUD
│   │   │   │
│   │   │   ├── chat/                        # Sheba AI conversations & action confirmations
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # POST message, GET history, POST actions/{id}/confirm|cancel
│   │   │   │   ├── service.py               # Message handling, runtime invocation, action confirm/cancel
│   │   │   │   ├── schemas.py               # ChatMessage, ChatResponse, PendingActionCard
│   │   │   │   └── repository.py            # Chat session, message, and pending_actions docs
│   │   │   │
│   │   │   ├── doctor/                      # Doctor profiles and search
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # GET search, GET profile, PATCH profile
│   │   │   │   ├── service.py               # Search logic, profile management
│   │   │   │   ├── schemas.py               # DoctorProfile, DoctorSearchResult
│   │   │   │   └── repository.py            # Doctor document queries
│   │   │   │
│   │   │   ├── appointment/                 # Appointment requests and management
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # POST /appointments, GET list/detail, /confirm, /reject, /cancel, /complete, PATCH /summary-permission
│   │   │   │   ├── service.py               # Transactional lifecycle, visibility allowlists, generic push hooks
│   │   │   │   ├── schemas.py               # AppointmentCreateRequest, Patient/Doctor views
│   │   │   │   └── repository.py            # Transactional appointment CRUD & queries
│   │   │   │
│   │   │   ├── prescription/                # Doctor-shared text prescriptions & patient confirmation
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # POST /appointments/{id}/prescriptions, GET /prescriptions/{id}, /confirm, /decline
│   │   │   │   ├── service.py               # Verified interaction review, MedicineService integration, generic push hooks
│   │   │   │   ├── schemas.py               # PrescriptionCreateRequest, review & confirmation schemas
│   │   │   │   └── repository.py            # Transactional prescription CRUD & idempotent confirm/decline
│   │   │   │
│   │   │   ├── guardian/                    # Guardian connections and data sharing
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # POST connect, GET patients, GET status
│   │   │   │   ├── service.py               # Invite code, accept/revoke logic
│   │   │   │   ├── schemas.py               # GuardianLink, PatientStatus
│   │   │   │   └── repository.py            # Guardian link docs, filtered patient data
│   │   │   │
│   │   │   ├── notification/                # Push notification management
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # PUT /notification/fcm-token, GET history
│   │   │   │   ├── service.py               # Channel orchestration, send logic
│   │   │   │   ├── schemas.py               # NotificationMessage, FCMTokenUpdate
│   │   │   │   ├── repository.py            # Notification log, FCM token storage
│   │   │   │   └── channels/                # Notification channel implementations
│   │   │   │       ├── __init__.py
│   │   │   │       ├── base.py              # NotificationChannel ABC
│   │   │   │       ├── fcm.py               # FCM push (MVP)
│   │   │   │       └── whatsapp.py          # WhatsApp Business API (stub, Phase 2)
│   │   │   │
│   │   │   ├── admin/                       # Admin operations
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # GET pending doctors, PATCH verify
│   │   │   │   ├── service.py               # Verification logic
│   │   │   │   ├── schemas.py               # DoctorVerification
│   │   │   │   └── repository.py            # Doctor status updates
│   │   │   │
│   │   │   ├── cron/                        # Internal cron endpoints
│   │   │   │   ├── __init__.py
│   │   │   │   ├── router.py                # GET /internal/cron/missed-doses
│   │   │   │   ├── service.py               # Missed-dose detection and processing
│   │   │   │   └── schemas.py               # CronResult
│   │   │   │
│   │   │   └── pdf/                         # Doctor summary PDF generation (Slice 5.3 Part 1)
│   │   │       ├── __init__.py
│   │   │       ├── router.py                # POST /pdf/doctor-summary, GET /appointments/{id}/summary.pdf
│   │   │       ├── schemas.py               # Request & query validation (language, days, note)
│   │   │       ├── repository.py            # Single-field reads, summary_access_logs, PDF rate limit counter
│   │   │       ├── builder.py               # SummaryBuilder (data collection, allowlists, English digits, 12h times)
│   │   │       ├── renderer.py              # HTML template rendering (stdlib html.escape, no Jinja2) + WeasyPrint threadpool/semaphore
│   │   │       ├── service.py               # Auth checks, orchestration, audit logging, metrics-only logging
│   │   │       └── templates/               # HTML templates for WeasyPrint
│   │   │           └── doctor_summary.html  # A4 (<= 2 pages) bilingual template referencing app/pdf/fonts/
│   │   │
│   │   ├── data/                            # Static reference data (JSON)
│   │   │   ├── specialties.json             # Canonical doctor specialty IDs and bilingual labels [REVIEW]
│   │   │   └── specialty_hints.json         # Triage reason_code & condition -> specialty hints [REVIEW]
│   │   │
│   │   ├── pdf/                             # Bundled PDF font assets (Prompt 0)
│   │   │   └── fonts/
│   │   │       ├── NotoSansBengali-Regular.ttf
│   │   │       ├── NotoSansBengali-Bold.ttf
│   │   │       ├── NotoSans-Regular.ttf
│   │   │       └── NotoSans-Bold.ttf
│   │   │
│   │   └── agents/                          # AI agent runtime & tool registry
│   │       ├── __init__.py
│   │       ├── base.py                      # BaseAgent ABC, AgentInput, AgentOutput
│   │       ├── registry.py                  # ToolDefinition & shared Tool Registry
│   │       ├── runtime.py                   # Single-call tool-calling runner, arg validation, pending action staging
│   │       ├── confirmation.py              # Deterministic yes/no confirmation matcher
│   │       ├── confirmation_words.json      # Curated yes/no words (bn/en/banglish) [REVIEW]
│   │       ├── time_words.json              # Vague time words -> HH:MM mapping [REVIEW]
│   │       ├── orchestrator.py              # Pipeline entry (RED rules -> yes/no -> deterministic reads -> runtime)
│   │       ├── triage.py                    # Safety rules + triage metadata helpers
│   │       ├── triage_rules.json            # Deterministic RED safety rules [REVIEW]
│   │       ├── medicine.py                  # Deterministic medicine read fast-path hook (Slice 4.3)
│   │       ├── medicine_reads.py            # Deterministic medicine/reading formatters & fuzzy matcher
│   │       ├── medicine_intents.json        # Strict fast-path phrases, aliases, extra symptoms [REVIEW]
│   │       ├── interactions.py              # Shared verified-only drug interaction engine (Slice 4.3)
│   │       ├── interactions.json            # Drug interaction entries (verified-only in prod) [REVIEW]
│   │       ├── guardian_alert.py            # Decides and sends guardian notifications
│   │       ├── doctor_match.py              # Deterministic Doctor Match service (no LLM; Slice 5.3 Part 2)
│   │       ├── tools/                       # Domain tools registered into Tool Registry
│   │       │   ├── __init__.py              # Registers tools (doctor/family/records tools added in later slices)
│   │       │   ├── appointment_tools.py     # Appointment chat tools (request_appointment, list_appointments)
│   │       │   ├── doctor_tools.py          # Doctor chat tools (search_doctors, suggest_doctors, generate_doctor_summary)
│   │       │   ├── medicine_tools.py        # Medicine Agent v2 tools (add/update/deactivate/list/doses/undo)
│   │       │   └── reading_tools.py         # Health tracking tools (record_reading, get_latest_readings)
│   │       ├── prompts/                     # System prompts and prompt templates
│   │       │   ├── triage_prompt.py         # Triage classification prompt
│   │       │   ├── orchestrator_prompt.py   # Intent classification prompt
│   │       │   └── doctor_match_prompt.py   # Doctor recommendation prompt
│   │       ├── safety_rules.py              # Deterministic red/yellow rules
│   │       ├── llm/                         # Provider-agnostic LLM wrapper
│   │       │   ├── __init__.py
│   │       │   ├── base.py                  # LLMProvider ABC (generate + generate_with_tools)
│   │       │   ├── gemini.py                # Google Gemini implementation (google-genai)
│   │       │   ├── claude.py                # Anthropic Claude implementation
│   │       │   └── factory.py               # Provider factory from config
│   │       └── stubs/                       # Phase 2 agent stubs
│   │           ├── records.py               # Records Agent (not implemented)
│   │           ├── intake.py                # Intake Agent (not implemented)
│   │           └── lifestyle.py             # Lifestyle Agent (not implemented)
│   │
│   └── tests/                               # Backend tests
│       ├── conftest.py                      # Fixtures: test client, mock Firestore
│       ├── unit/                            # Unit tests (service + agent logic)
│       │   ├── test_auth_service.py
│       │   ├── test_medicine_service.py
│       │   ├── test_triage_agent.py
│       │   ├── test_safety_rules.py
│       │   └── ...
│       ├── integration/                     # Integration tests (API endpoints)
│       │   ├── test_auth_endpoints.py
│       │   ├── test_medicine_endpoints.py
│       │   └── ...
│       └── fixtures/                        # Shared test data
│           ├── users.py                     # Sample user documents
│           ├── medicines.py                 # Sample medicine data
│           └── readings.py                  # Sample sugar/BP readings
│
├── mobile/                                  # Flutter app
│   ├── pubspec.yaml                         # Dependencies
│   ├── analysis_options.yaml                # Lint rules
│   ├── android/                             # Android platform files
│   ├── ios/                                 # iOS platform files (future)
│   │
│   ├── lib/                                 # Dart source code
│   │   ├── main.dart                        # App entry point, provider scope
│   │   │
│   │   ├── core/                            # Shared app infrastructure
│   │   │   ├── config/
│   │   │   │   └── app_config.dart          # API URL, env settings
│   │   │   ├── theme/
│   │   │   │   ├── app_theme.dart           # Light/dark theme definitions
│   │   │   │   ├── app_colors.dart          # Color palette
│   │   │   │   └── app_typography.dart      # Text styles, Bangla font config
│   │   │   ├── routing/
│   │   │   │   ├── app_router.dart          # GoRouter config with guards
│   │   │   │   └── route_names.dart         # Named route constants
│   │   │   ├── network/
│   │   │   │   ├── api_client.dart          # Dio singleton + interceptors
│   │   │   │   ├── auth_interceptor.dart    # Attaches Firebase ID token
│   │   │   │   └── api_exceptions.dart      # Typed HTTP error mapping
│   │   │   ├── l10n/
│   │   │   │   ├── app_bn.arb              # Bangla strings
│   │   │   │   └── app_en.arb              # English strings
│   │   │   └── utils/
│   │   │       ├── date_utils.dart          # Bangla/English date formatting
│   │   │       ├── validators.dart          # Form validation helpers
│   │   │       └── constants.dart           # App-wide constants
│   │   │
│   │   ├── features/                        # Feature modules
│   │   │   ├── auth/
│   │   │   │   ├── data/
│   │   │   │   │   ├── auth_repository.dart   # API calls for register/login
│   │   │   │   │   └── auth_models.dart       # Request/response models
│   │   │   │   ├── providers/
│   │   │   │   │   └── auth_provider.dart     # Auth state + token management
│   │   │   │   └── screens/
│   │   │   │       ├── login_screen.dart       # Email/Google sign-in
│   │   │   │       ├── register_step1_screen.dart # Account basics
│   │   │   │       ├── register_step2_screen.dart # Health profile (optional)
│   │   │   │       └── consent_screen.dart    # Data usage consent
│   │   │   │
│   │   │   ├── home/
│   │   │   │   ├── data/
│   │   │   │   │   └── dashboard_repository.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── dashboard_provider.dart
│   │   │   │   ├── screens/
│   │   │   │   │   └── home_screen.dart       # Patient dashboard
│   │   │   │   └── widgets/
│   │   │   │       ├── medicine_card.dart      # Today's doses
│   │   │   │       ├── health_snapshot.dart    # Latest readings
│   │   │   │       ├── tip_card.dart           # Daily tip (static in MVP)
│   │   │   │       └── sos_button.dart         # Emergency quick access
│   │   │   │
│   │   │   ├── chat/
│   │   │   │   ├── data/
│   │   │   │   │   ├── chat_repository.dart
│   │   │   │   │   └── chat_models.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── chat_provider.dart
│   │   │   │   ├── screens/
│   │   │   │   │   └── chat_screen.dart       # Sheba AI chat interface
│   │   │   │   └── widgets/
│   │   │   │       ├── message_bubble.dart     # Chat message display
│   │   │   │       ├── action_confirmation_card.dart # Pending write action confirm/cancel card
│   │   │   │       ├── voice_input_button.dart # Bangla/English STT
│   │   │   │       ├── severity_banner.dart    # Green/yellow/red indicator
│   │   │   │       └── emergency_card.dart     # Hospital list + 999
│   │   │   │
│   │   │   ├── medicine/
│   │   │   │   ├── data/
│   │   │   │   │   ├── medicine_repository.dart
│   │   │   │   │   └── medicine_models.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── medicine_provider.dart
│   │   │   │   ├── screens/
│   │   │   │   │   ├── medicine_list_screen.dart # All medicines + schedule
│   │   │   │   │   ├── add_medicine_screen.dart  # Manual medicine entry
│   │   │   │   │   └── adherence_screen.dart     # Weekly adherence chart
│   │   │   │   └── widgets/
│   │   │   │       ├── dose_tile.dart
│   │   │   │       └── adherence_chart.dart
│   │   │   │
│   │   │   ├── reading/
│   │   │   │   ├── data/
│   │   │   │   │   ├── reading_repository.dart
│   │   │   │   │   └── reading_models.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── reading_provider.dart
│   │   │   │   ├── screens/
│   │   │   │   │   ├── add_reading_screen.dart    # Sugar or BP entry
│   │   │   │   │   └── reading_history_screen.dart # Trend chart + history
│   │   │   │   └── widgets/
│   │   │   │       └── trend_chart.dart
│   │   │   │
│   │   │   ├── doctor/
│   │   │   │   ├── data/
│   │   │   │   │   ├── doctor_repository.dart
│   │   │   │   │   └── doctor_models.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── doctor_provider.dart
│   │   │   │   ├── screens/
│   │   │   │   │   ├── doctor_search_screen.dart  # Search by specialty/area
│   │   │   │   │   ├── doctor_profile_screen.dart # Doctor detail view
│   │   │   │   │   └── appointment_list_screen.dart
│   │   │   │   └── widgets/
│   │   │   │       └── doctor_card.dart
│   │   │   │
│   │   │   ├── family/
│   │   │   │   ├── data/
│   │   │   │   │   ├── guardian_repository.dart
│   │   │   │   │   └── guardian_models.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── guardian_provider.dart
│   │   │   │   ├── screens/
│   │   │   │   │   ├── family_screen.dart         # Guardian list
│   │   │   │   │   ├── invite_screen.dart         # Show/share invite code
│   │   │   │   │   └── connect_screen.dart        # Enter invite code
│   │   │   │   └── widgets/
│   │   │   │       └── guardian_card.dart
│   │   │   │
│   │   │   ├── profile/
│   │   │   │   ├── data/
│   │   │   │   │   └── profile_repository.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── profile_provider.dart
│   │   │   │   └── screens/
│   │   │   │       ├── profile_screen.dart        # View/edit health profile
│   │   │   │       └── settings_screen.dart       # Language, logout
│   │   │   │
│   │   │   ├── guardian_home/
│   │   │   │   ├── data/
│   │   │   │   │   └── guardian_dashboard_repository.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── guardian_dashboard_provider.dart
│   │   │   │   ├── screens/
│   │   │   │   │   └── guardian_dashboard_screen.dart  # Patient status view
│   │   │   │   └── widgets/
│   │   │   │       ├── patient_medicine_status.dart
│   │   │   │       ├── patient_readings.dart
│   │   │   │       └── alert_history.dart
│   │   │   │
│   │   │   ├── doctor_home/
│   │   │   │   ├── data/
│   │   │   │   │   └── doctor_dashboard_repository.dart
│   │   │   │   ├── providers/
│   │   │   │   │   └── doctor_dashboard_provider.dart
│   │   │   │   ├── screens/
│   │   │   │   │   ├── doctor_dashboard_screen.dart   # Appointment requests
│   │   │   │   │   └── patient_summary_screen.dart    # View patient PDF
│   │   │   │   └── widgets/
│   │   │   │       └── appointment_request_card.dart
│   │   │   │
│   │   │   └── emergency/
│   │   │       ├── data/
│   │   │       │   └── emergency_repository.dart
│   │   │       ├── screens/
│   │   │       │   └── emergency_screen.dart      # SOS: hospitals, 999, alert
│   │   │       └── widgets/
│   │   │           └── hospital_list.dart         # Curated list + distance
│   │   │
│   │   └── shared/                              # Cross-feature shared code
│   │       ├── widgets/
│   │       │   ├── loading_overlay.dart
│   │       │   ├── error_banner.dart
│   │       │   ├── role_badge.dart
│   │       │   └── bangla_text.dart              # Bangla text rendering helper
│   │       ├── models/
│   │       │   └── user_model.dart               # Shared user/role model
│   │       └── providers/
│   │           ├── user_provider.dart             # Current user state
│   │           └── locale_provider.dart           # Language selection
│   │
│   ├── test/                                    # Flutter tests
│   │   ├── unit/                                # Provider and model tests
│   │   ├── widget/                              # Widget tests
│   │   └── integration/                         # Integration/E2E tests
│   │
│   └── assets/                                  # Static assets
│       ├── images/                              # App images, icons
│       ├── fonts/                               # Bundled Bangla fonts
│       │   └── NotoSansBengali/
│       ├── hospitals/                           # Curated hospital list JSON
│       │   └── hospitals_bd.json
│       └── l10n/                                # Generated localization
│
├── admin/                                       # Minimal admin web panel
│   ├── index.html                               # Single-page admin UI
│   ├── style.css                                # Admin panel styles
│   └── app.js                                   # Doctor verification logic
│   # NOTE: The admin panel is a minimal static site.
│   # It uses Firebase Auth (admin email login) and calls
│   # the same FastAPI backend endpoints.
│   # Alternative: build as Flutter web from the same codebase.
│
├── .github/                                     # CI/CD configuration
│   └── workflows/
│       ├── backend-ci.yml                       # Lint + test backend on PR
│       └── mobile-ci.yml                        # Lint + test Flutter on PR
│
├── .gitignore                                   # Git ignore rules
├── LICENSE                                      # MIT License
└── README.md                                    # Project overview and setup guide
```

---

## Notes

1. **Phase 2 stubs** exist in `backend/app/agents/stubs/` — they raise `NotImplementedError` and serve as extension points for Records, Intake, and Lifestyle agents.

2. **The admin panel** (`admin/`) is a minimal HTML/CSS/JS page for doctor verification. It authenticates via Firebase Auth (admin email) and calls the same FastAPI endpoints. This avoids adding a full framework for a single admin screen.

3. **Hospital data** (`mobile/assets/hospitals/hospitals_bd.json`) is a curated static list of major hospitals in Bangladesh with name, address, latitude, longitude, and phone number. The app calculates distance using the device GPS. Google Maps is opened for directions.

4. **Localization** files (`app_bn.arb`, `app_en.arb`) use Flutter's `intl` package. Every user-facing string goes through localization — no hardcoded strings.

5. **Each feature folder** in Flutter follows the same `data/ → providers/ → screens/ → widgets/` structure for consistency and discoverability.

---

## Design System

All UI code in `mobile/lib/` shares the Material 3 design system defined in `mobile/lib/core/theme/app_theme.dart` and reusable UI primitives in `mobile/lib/shared/widgets/`. `main.dart` wires `AppTheme.lightTheme`, `AppTheme.darkTheme`, and `ThemeMode.system`.

### Tokens (`mobile/lib/core/theme/app_theme.dart`)

- **Core brand & font:** `AppTheme.primaryColor` (`#006A60` seed), `AppTheme.fontFamily` (`NotoSansBengali`).
- **Spacing (`AppSpacing`):** `xs` (4), `sm` (8), `md` (12), `lg` (16), `xl` (24), `xxl` (32).
- **Radius (`AppRadius`):** `chip` (8 / `chipBorder`), `button` (12 / `buttonBorder`), `card` (16 / `cardBorder`).
- **Typography:** Bangla-friendly Material 3 `TextTheme` (body minimum 16sp, bold titles) plus `Theme.of(context).textTheme.metric` (32sp bold tabular figures for sugar/BP readings).
- **Semantic colors (`AppColors` `ThemeExtension`):** `success`, `warning`, `danger`, `info` with `on*`, `*Container`, and `on*Container` variants for both light and dark themes. Access safely anywhere via `AppColors.of(context)` or `context.appColors`.
- **Component themes:** `AppBar`, `Card`, `FilledButton` (56dp min height), `ElevatedButton`, `OutlinedButton`, `TextButton` (48dp min height), `InputDecoration` (filled, rounded), `Chip`, `NavigationBar`, `SnackBar` (floating), `Dialog`, `BottomSheet`, `ListTile`, `Divider`, and `FloatingActionButton`.

### Shared Widgets (`mobile/lib/shared/widgets/`)

- `app_card.dart` — **`AppCard`**: Standard rounded card with configurable `padding`, optional `onTap`, optional `title` header with `icon` and `trailing` widget.
- `section_header.dart` — **`SectionHeader`**: Section title row with optional leading `icon` and optional `"See all"` action (`onAction`, localized via `AppLocalizations.seeAll`, or custom `trailing`).
- `primary_button.dart` — **`PrimaryButton`**: Full-width 56dp `FilledButton` with `isLoading` spinner (disables tap while loading) and optional `icon`.
- `state_views.dart` — **`LoadingView`**, **`EmptyStateView`**, **`ErrorStateView`**: Consistent loading, empty (icon, title, optional message/action), and error (semantic danger icon, message, localized retry button) placeholders for both screens and section cards.
- `status_chip.dart` — **`StatusChip`**: Compact semantic badge supporting `StatusChipVariant` (`success`, `warning`, `danger`, `info`, `neutral`) backed by `AppColors`.
- `metric_tile.dart` — **`MetricTile`**: Reading summary card showing `label`, large tabular `value`, `unit`, optional `subtitle`, and optional `statusColor`.
