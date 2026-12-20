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

## Development roadmap
1. Build a multi-question exam editor and question bank.
2. Add secure authentication and institution/student accounts.
3. Add a real database, server-side scoring and admin/student dashboards.
4. Add subscription billing and institution management.
5. Finish secure backend integration and production testing.
6. Package and test the Android application for Play Store submission.

## Important
The current dashboard is a frontend prototype. Demo data is stored in the browser using local storage. It is not yet a secure live examination service: accounts, server-side data, institution separation, payments and production exam security still need to be implemented.

## Backend foundation
The initial Supabase/PostgreSQL schema and setup instructions are in the `supabase/` folder. The schema has not been applied to a live Supabase project yet.

## Installable web app
The repository includes a web app manifest and service worker. PWA installation requires deployment over HTTPS (for example, GitHub Pages). Offline caching covers the app shell only; live exam operations require a connected backend.

## Website deployment
A GitHub Actions workflow is included at `.github/workflows/deploy-pages.yml`. It publishes the static website when code is pushed to `main`.

To enable the first deployment, open the repository **Settings → Pages** and set the build/deployment source to **GitHub Actions** if GitHub asks for it. Then check the **Actions** tab for the deployment result. The public website URL is shown by the completed deployment job.

## Backend status
The Supabase schema and authenticated submission Edge Function are source files only. A Supabase project still needs to be created and connected before sign-in, saved institution data and live exam submission can work.
