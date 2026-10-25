#!/usr/bin/env python3
"""
Helper script to authenticate a test user via Firebase Auth REST API
(accounts:signInWithPassword) and print the ID token to stdout.
"""

import argparse
import os
from pathlib import Path
import sys

from dotenv import load_dotenv
import httpx


def main() -> None:
    # Look for .env in the backend root directory (parent of scripts/)
    backend_dir = Path(__file__).resolve().parent.parent
    env_path = backend_dir / ".env"
    if env_path.is_file():
        load_dotenv(dotenv_path=env_path)
    else:
        load_dotenv()

    api_key = os.getenv("FIREBASE_WEB_API_KEY")
    if not api_key or not api_key.strip():
        print(
            "Error: FIREBASE_WEB_API_KEY is not set or empty in .env.\n"
            "Please obtain your Web API Key from the Firebase Console (Project Settings > General)\n"
            "and add FIREBASE_WEB_API_KEY=<your-key> to backend/.env.",
            file=sys.stderr,
        )
        sys.exit(1)

    parser = argparse.ArgumentParser(
        description="Authenticate via Firebase Auth REST API and print ID token."
    )
    parser.add_argument("email", nargs="?", help="Firebase user email")
    parser.add_argument("password", nargs="?", help="Firebase user password")
    parser.add_argument("-e", "--email", dest="opt_email", help="Firebase user email")
    parser.add_argument("-p", "--password", dest="opt_password", help="Firebase user password")
    args = parser.parse_args()

    email = args.opt_email or args.email
    password = args.opt_password or args.password

    if not email:
        email = input("Email: ").strip()
    if not password:
        import getpass
        password = getpass.getpass("Password: ").strip()

    if not email or not password:
        print("Error: Both email and password are required.", file=sys.stderr)
        sys.exit(1)

    url = (
        "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword"
        f"?key={api_key.strip()}"
    )
    payload = {
        "email": email,
        "password": password,
        "returnSecureToken": True,
    }

    try:
        response = httpx.post(url, json=payload, timeout=15.0)
        data = response.json()
    except Exception as exc:
        print(f"Network error connecting to Firebase Auth API: {exc}", file=sys.stderr)
        sys.exit(1)

    if response.status_code != 200:
        error_info = data.get("error", {})
        error_msg = error_info.get("message", f"HTTP {response.status_code}")
        print(f"Firebase authentication failed ({response.status_code}): {error_msg}", file=sys.stderr)
        sys.exit(1)

    id_token = data.get("idToken")
    if not id_token:
        print("Error: No idToken found in Firebase Auth response.", file=sys.stderr)
        sys.exit(1)

    # Print the ID token only to stdout
    print(id_token)


if __name__ == "__main__":
    main()
