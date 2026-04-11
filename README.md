# Exodus Mobile App (Flutter Wrapper)

This is a lightweight Flutter mobile application designed to instantly wrap the live Exodus Attendance System using a WebView.

## Setup Instructions

Since the core `main.dart` and `pubspec.yaml` have been scaffolded for you, follow these steps to build the application into a native APK/iOS app:

1. **Initialize the Flutter Project structure:**
   Open your terminal in this directory (`D:\flutter`) and run:
   ```bash
   flutter create .
   ```
   *(If it asks to overwrite `lib/main.dart` or `pubspec.yaml`, type `N` or choose "No" to keep the custom Wrapper code).*

2. **Add Android Internet Permissions:**
   Open `android/app/src/main/AndroidManifest.xml` and insert the following line right above the `<application>` tag:
   ```xml
   <uses-permission android:name="android.permission.INTERNET" />
   ```

3. **Fetch Dependencies & Run:**
   ```bash
   flutter pub get
   flutter run
   ```

## Features
- Dynamic loading indicator.
- Fully transparent backgrounds mapping to the Glassmorphism frontend.
- Native `SafeArea` padding preventing iOS/Android notch overlap.
