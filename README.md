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
## ⚙️ Installation & Setup

### 1. Clone the Repository

```bash
git clone https://github.com/junaed1031/ShebaBondhu.git

cd ShebaBondhu
```

### 2. Mobile Application Setup

Navigate to the mobile directory:

```bash
cd mobile
```

Install dependencies:

```bash
flutter pub get
```

Configure Firebase for your development environment and ensure the required Firebase configuration files are available.

Run the application:

```bash
flutter run
```

### 3. Backend Setup

Navigate to the backend directory:

```bash
cd backend
```

Create a virtual environment:

```bash
python -m venv .venv
```

Activate the virtual environment.

**Windows:**

```bash
.venv\Scripts\activate
```

Install dependencies:

```bash
pip install -r requirements.txt
```

Configure environment variables using `.env.example` as a reference.

Add your Firebase service account credentials securely. Never commit private keys or `.env` files to GitHub.

Start the backend server:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

### 4. API Documentation

After starting the backend, access the interactive API documentation:

- Swagger UI: [http://127.0.0.1:8000/docs](http://127.0.0.1:8000/docs)
- ReDoc: [http://127.0.0.1:8000/redoc](http://127.0.0.1:8000/redoc)
- Health Check: [http://127.0.0.1:8000/health](http://127.0.0.1:8000/health)

## 🔐 Security & Privacy

- Firebase-based authentication.
- Secure password handling through Firebase Authentication.
- Backend authentication using Firebase ID tokens.
- Role-based access control.
- Sensitive credentials are stored outside the source code.
- Patient healthcare information should be accessed only by authorized users.

## 🩺 Important Disclaimer

ShebaBondhu is designed to provide healthcare assistance, medication management, reminders, and general health information.

**It is not a replacement for professional medical advice, diagnosis, or treatment.** Users should always consult qualified healthcare professionals for medical decisions.

## 🚀 Future Roadmap

- AI-powered healthcare assistant.
- Improved patient-guardian communication.
- Advanced medication adherence analytics.
- Enhanced notification and alert system.
- Multilingual support (Bangla & English).
- Web-based guardian dashboard.
- Cloud deployment and scalability improvements.

## 👨‍💻 Development Team

**Developed by Ellitta Tech**

We are working to make healthcare assistance smarter, simpler, and more accessible through technology.

**Project:** ShebaBondhu
**Organization:** Ellitta Tech
**GitHub:** [junaed1031](https://github.com/junaed1031)

---

\<p align="center">   Made with ❤️ to make healthcare more accessible. \</p>
