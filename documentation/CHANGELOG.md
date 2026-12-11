
## Student classification, co-admins and student sign-ins
- Students now have a gender, and the list filters by class, gender, age band and subject (course). `GET /students/facets/` supplies the filter choices.
- Only the main administrator (the initial super admin) can add, reset or switch off co-admins (role "admin"). Nobody can switch off the main admin.
- Head teachers can now admit students and create or reset a student's sign-in password. Trainers stay view-only.
- Student screen: "Student sign-in" card to create an account or reset its password.

## Staff in charge and daily attendance
- Each student can be assigned to one staff member (`POST /students/<id>/assign/`). Admins and anyone who manages students assign anyone; other staff can take an unassigned student or hand over one under them. Staff see (with full contact details) the students assigned to them.
- Daily attendance: `GET /day-attendance/roster/`, `POST /day-attendance/mark/`, `GET /day-attendance/summary/` (admin), `GET /day-attendance/history/`. Staff mark only their own students; admin marks anyone. Re-saving a day corrects it, future days are refused, and an absence alerts the family.
- New permissions `students.assign` and `attendance.mark` (migration 0006). Admin dashboard "Present today" now includes these marks.
- Apps: new Attendance tab (admin gets Overview + Mark), "Staff in charge" and attendance history on the student screen. Admin "Course videos" moved under More.

## New look
- Pastel palette (coral, teal, amber, lavender, orange on warm cream, near-black ink) and rounder 30px cards.
- Floating dark navigation pill with a round highlighted button that springs between tabs.
- Hero cards with drifting shapes, greeting row with avatar and alerts bell, three-tile stat rows, wide course cards with round arrow buttons, rounded bar charts with tracks, and a ranked staff leaderboard.
- Motion: staggered fade-and-slide entrances, counting numbers, bars and lines that grow, press-to-shrink on cards, animated tab switch.

## Student results and staff scores that follow them
- New results (`/performance/`): tests, school exam results, talent scores, skill scores and other, each with subject, marks out of, date and remarks. Staff record them for the students under their care; admin and student managers for anyone. Students and parents read their own. The family gets an alert for each new result.
- Student analytics now carry `performance` (grouped by kind with subject averages and recent items) and `combined_percent`. Daily attendance marks count in the attendance figure.
- Staff score now includes the average result and attendance of the students assigned to that staff member (`assigned_students` in the staff analytics).
- New permission `performance.record` (migration accounts 0007).

## Night-sky design and delivery
- Whole app restyled as a night-sky design: indigo gradient headers with twinkling stars, drawn low-poly planets, a rocket, a swipeable course-planet carousel with a yellow arrow button, a course page with an overlapping planet and a video card, and matching splash and sign-in screens.
- Production photos: uploads go to a persistent volume and nginx serves `/media/`.
- New `documentation/CLIENT_DELIVERY.md`: server, app signing, stores and the handover meeting.
