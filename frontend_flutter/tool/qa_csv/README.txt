EduFlow isolated QA CSV import pack

FICTIONAL DATA ONLY. Use on the private design preview or disposable QA tenant, never a live school or production database. Every email ends in the reserved .invalid domain; phone values begin 000 and are deliberately non-dialable; password examples are only disposable QA strings. No real people, messages, payments, or domains.

1. Choose Principal/Owner on the private QA preview. The preview already contains 480 students and 144 faculty. Open Students > Import CSV, choose students-120.csv, confirm Import students. Expect 120 additions and 0 skipped on a fresh preview; retry of the same file should skip duplicates. Preview class_name values match Grade 1 A through Grade 12 J.
2. Open Faculty > Import CSV. Upload each of faculty-40-batch-1.csv, -2.csv, -3.csv in order, confirming each batch. Current uploader has a hard 50-row limit and requests confirmation before issuing one existing teacher-create request per row. Each valid batch contains 40 records, 120 total. Repeated emails are rejected and a failed teacher row stops the batch.
3. Search for CSV Sample Student 120 and CSV Sample Faculty 120, inspect record fields and pagination, and check at narrow phone and desktop widths. Full browser reload resets imported preview records (in-memory QA data, not persisted as school records).

Supported bulk CSV workflows in current Flutter frontend: Students and Faculty only. No actual bulk CSV import exists for subjects, classes, payroll, fees, library, attendance, notices, invoices, emails or invitations; those screens use linked sample records in the preview, not pretend CSV APIs.

Faculty file header exactly matches parseFacultyCsv supported keys. Student file header includes all fields documented by Student Bulk Import screen. The current frontend has no backend bulk-import implementation in this checkout, so actual deployment contract including class-name matching and real database constraints must be checked in a disposable backend test environment before production. The preview mock accepts its sample class labels. Native file-picker/browser and upload behavior need separate end-user testing.

4. Optional single-class overload test: use students-class-roster-120.csv to add 120 separate fictional learners to Grade 1 A. Fresh preview: 4 existing + 120 = 124 linked students in that class. Retrying skips all 120 duplicates. This intentionally exceeds normal fixture capacity to exercise class filtering and roster pagination, so use only isolated preview, never a live school.
