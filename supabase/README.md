# Supabase backend setup

This folder contains the first PostgreSQL schema for AD ExamHub.

## What the schema provides
- Multiple institutions in one platform.
- Institution memberships with owner, admin, examiner and student roles.
- Exams with draft, published and closed states.
- Questions and a separate answer-key table.
- Student attempts and submitted answers.
- Row Level Security (RLS) policies for institution separation.

## Apply it to a Supabase project
1. Create a Supabase project in your own account.
2. Open **SQL Editor** in the Supabase dashboard.
3. Open `schema.sql` from this repository, copy its contents and run it in the SQL Editor.
4. Confirm that the tables and policies were created in the Table Editor.
5. Keep the project URL and anon/publishable key for the frontend integration stage. Never put a service-role key in browser code or share it in chat.

## Important limitations
- This is an initial schema foundation, not a deployed backend.
- No Supabase project has been created or connected yet.
- Account sign-up, email verification, institution onboarding, invitations and password recovery still need application flows.
- Exam submission and grading must be implemented in a trusted server-side function. Do not calculate or trust final scores from the browser.
- Review and test all RLS policies before using real student information or running live exams.
- The schema intentionally keeps correct answers in a separate table so student-facing question reads do not reveal the answer key.

## Next implementation stage
Connect the frontend to Supabase Auth and these tables, then add server-side exam submission/scoring, institutional membership invitations, audit logs and production testing.
