# ShebaBondhu – Your Healthcare Companion ❤️

**ShebaBondhu** is an AI-powered healthcare assistance and medication management platform designed to make healthcare support more accessible, especially for elderly people and individuals who need regular medication assistance.

The platform connects patients with their guardians through smart medication reminders, missed-dose alerts, and AI-assisted healthcare guidance. Its goal is to help people manage their daily healthcare routines while keeping their loved ones informed and connected.

---

## 🎯 Project Vision

To build a reliable, accessible, and intelligent healthcare companion that helps individuals manage their healthcare routines independently while allowing family members and guardians to stay informed.

## ✨ Key Features

- **User Authentication:** Secure registration and login using Firebase Authentication.
- **Patient Management:** Manage personal information and healthcare-related profiles.
- **Medication Management:** Add, update, and manage prescribed medications.
- **Smart Medication Reminders:** Receive local notifications for scheduled medications.
- **Missed-Dose Detection:** Automatically identify missed medication schedules.
- **Guardian Notification:** Notify guardians when a patient misses a scheduled dose.
- **AI Healthcare Assistance:** Provide AI-assisted general healthcare information and guidance.
- **Guardian Support:** Connect patients with their guardians for better healthcare monitoring.

## 🛠️ Technology Stack

### Mobile Application

- Flutter
- Dart
- Material Design
- Firebase Authentication
- Firebase Core
- Flutter Local Notifications

### Backend

- Python
- FastAPI
- Firebase Admin SDK
- REST API
- Uvicorn

### Database & Cloud Services

- Firebase Authentication
- Cloud Firestore
- Firebase Cloud Messaging (FCM)

### Development Tools

- Visual Studio Code
- Git & GitHub
- Postman / Swagger UI
- Android Studio (Android SDK)

## 🏗️ Project Architecture

ShebaBondhu follows a client-server architecture.

```text
                 ShebaBondhu
                      |
          +-----------+-----------+
          |                       |
     Flutter App              FastAPI Backend
          |                       |
          |                 Firebase Admin SDK
          |                       |
          +-----------+-----------+
                      |
               Firebase Services
                      |
          +-----------+-----------+
          |                       |
     Authentication          Firestore
          |
     Patient & Guardian
        Management
```

## 📂 Project Structure

```text
ShebaBondhu/
│
├── mobile/                     # Flutter mobile application
│   ├── lib/
│   │   ├── core/
│   │   ├── features/
│   │   └── main.dart
│   ├── android/
│   └── pubspec.yaml
│
├── backend/                    # FastAPI backend
│   ├── app/
│   │   ├── main.py
│   │   ├── core/
│   │   ├── api/
│   │   └── ...
│   ├── requirements.txt
│   └── .env.example
│
└── README.md
```
