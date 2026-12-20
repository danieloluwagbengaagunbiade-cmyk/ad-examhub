# TIMELESS PREP

A mobile-friendly CBT practice website for JAMB, WAEC and NECO preparation.

## Included in this starter build
- Public landing page for TIMELESS PREP
- Student practice portal with JAMB, WAEC and NECO selection
- Science, Art and Commercial subject groups
- Subject-based tests and timed multiple-choice practice
- Automatic objective marking and local result history
- Question manager with JSON import/export
- Responsive layout and basic installable/offline app shell

## Important current limitation
This is a **front-end starter/demo**, not yet a live multi-student service. Questions and results are stored in the browser's local storage. This means each device/browser has its own question bank and result history; an administrator adding a question on one device does not publish it to other students. There is no real student account, shared database, admin password, online synchronisation or payment system yet.

## How to test
Open the deployed site and select **Start free practice**. To add questions, open **Question manager**, select the exam/group/subject, fill the test title and question/options, then select the correct answer and press **Add question**. Repeat to build a 50-question test. Export the question bank as JSON to back it up, or import a previously exported bank on another browser.

## Next production stage
Connect a secure hosted database and authentication, create separate admin/student roles, publish one shared question bank, synchronise results, add moderation and security controls, and test before accepting real student data or payments.

Only add original questions or material you have permission to use. Do not label practice questions as official past questions unless their source and permission are verified.
