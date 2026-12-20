# AD ExamHub

AD ExamHub is a mobile-friendly computer-based testing platform concept by AD Web Solution.

## Current build
- Responsive product landing page
- Royal-purple, electric-blue and soft-white visual identity
- Interactive administrator dashboard preview
- Student CBT demo with multiple-choice questions and countdown timer
- Automatic marking and result history
- Demo exams and results saved locally in the browser
- Installable PWA manifest, app icon and basic offline shell caching

## Try the demo
Open `index.html` on the deployed site and select **Try demo**, or open `dashboard.html`.

## Simple setup direction
This version does not use Supabase. The current demo runs in the browser and stores its sample data locally on that device.

## Important limitations
This is currently a frontend demonstration, not a live multi-school examination service. Local browser storage does not sync between students, devices or institutions. Real student accounts, shared question banks, institution separation, online results and payment processing require a backend service before public production use.

## Next development steps
1. Improve the exam editor and question bank.
2. Build a simple hosted backend for accounts, institutions, exams and results.
3. Connect the dashboards to that backend and test permissions.
4. Add subscription billing and institution management.
5. Complete security and production testing.
6. Package and test the Android application for Play Store submission.

## Installable web app
The repository includes a web app manifest and service worker. PWA installation requires deployment over HTTPS. Offline caching currently covers the app shell only.

## Website deployment
A GitHub Actions workflow is included at `.github/workflows/deploy-pages.yml`. It publishes the static website when code is pushed to `main`.

To enable deployment, open repository **Settings → Pages** and set the build/deployment source to **GitHub Actions** if GitHub asks for it. Check the **Actions** tab for the deployment result.
