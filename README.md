# MedTracker

**MedTracker** is a cross-platform Flutter mobile application for smart medication adherence, prescription digitization, pill inventory management, and caregiver/physician reporting.

## Features

- **Role-Based Authentication & Caregiver Linking:** Register and sign in as a **Patient** or **Caregiver**, link profiles via Patient ID, and manage per-patient caregiver alert preferences from the Account Details modal.
- **Two-Stage Prescription Scanner (OCR + Vision & RAG):** Capture or upload prescription images with cropping, normalize medical shorthand (`1+0+1`, `BD`, `TDS`, `OD`, `AC`, `PC`), and fall back to a Multimodal Gemini Vision + local RAG agent (`assets/prescription_rag_kb.json`) for low-clarity handwriting.
- **Persistent Dose Notifications:** Per-dose high-priority notifications (`flutter_local_notifications`) that remain active on the notification panel while `Pending` and auto-cancel once marked `Taken`.
- **Multi-Day Schedule & Pill Inventory:** Browse schedules across dates via a 7-day strip or date picker, automatically decrement tablet stock when doses are taken, and trigger quick `+15` refills on low stock.
- **Insights, AI Assistant & Doctor PDF Export:** View 7-day adherence trends, query a local read-only AI Medication & Adherence Assistant, and export printable Doctor PDF reports.

## Tech Stack

- **Framework:** Flutter & Dart (Material 3 Dark Theme)
- **State Management:** `provider` (`AppProvider`)
- **Local Database:** `sqflite` (7 relational tables: `USERS`, `CAREGIVER_PATIENTS`, `PRESCRIPTIONS`, `MEDICATIONS`, `MEDICATION_SCHEDULES`, `INVENTORY`, `ADHERENCE_LOGS`) & `shared_preferences`
- **OCR & AI:** `google_mlkit_text_recognition`, `image_picker`, `image_cropper`, `http` (Gemini Vision + RAG)
- **Notifications & Reporting:** `flutter_local_notifications`, `timezone`, `pdf`, `printing`

## Getting Started

1. **Install dependencies:**
   ```bash
   flutter pub get