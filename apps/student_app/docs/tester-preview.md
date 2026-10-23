# Tester preview

Run the student app without Firebase, accounts, student numbers, or join codes:

```powershell
flutter run --dart-define=TESTER_PREVIEW=true
```

In VS Code select **EduLearn · Tester (no login or code)**.

This mode plays the green student opening animation, then opens the homepage
with a local Tester profile. Characters can be changed from the homepage. The
home screen, quest progression, games, and rewards use the existing local progress
repository and save on this device. It does not connect to a teacher class or show
teacher-uploaded lessons. It never grants access to production Firebase data.

Production builds omit this flag and retain Firebase enrollment and class codes.
The Android tester APK must be rebuilt with this flag; the production APK cannot
be switched into tester mode by entering a code.
