-- VUA-SEN307 Database Systems - Week 9 Practical (Lab 7)
-- Views, Stored Procedures and Triggers
-- Database used in this practical: sen307

USE sen307;

-- =========================================================
-- PART 1: VIEW
-- =========================================================
CREATE OR REPLACE VIEW student_course_summary AS
SELECT
    s.student_id,
    s.matric_no,
    s.full_name,
    COUNT(e.course_id) AS total_courses
FROM Student s
LEFT JOIN Enrolment e
    ON s.student_id = e.student_id
GROUP BY s.student_id, s.matric_no, s.full_name;

-- Display the view
SELECT *
FROM student_course_summary
ORDER BY total_courses DESC;

-- Students with 3 or more courses
SELECT *
FROM student_course_summary
WHERE total_courses >= 3
ORDER BY total_courses DESC;

-- A view is better because it saves a reusable query, reduces repetition,
-- simplifies complex queries, and makes the database easier to maintain.


-- =========================================================
-- PART 2: STORED PROCEDURE
-- =========================================================
DROP PROCEDURE IF EXISTS enroll_student;

DELIMITER //

CREATE PROCEDURE enroll_student(IN p_student_id INT, IN p_course_id INT)
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM Enrolment
        WHERE student_id = p_student_id
          AND course_id = p_course_id
    ) THEN
        INSERT INTO Enrolment (student_id, course_id)
        VALUES (p_student_id, p_course_id);

        SELECT 'Enrolment successful' AS message;
    ELSE
        SELECT 'Student is already registered for this course' AS message;
    END IF;
END //

DELIMITER ;

-- Test success (uses student 11, who was added during Week 8, and course 2)
-- If this student/course pair is already enrolled, choose another unused course.
CALL enroll_student(11, 2);

-- Test duplicate: run the same call again
CALL enroll_student(11, 2);


-- =========================================================
-- PART 3: TRIGGER - MAXIMUM 40 STUDENTS PER COURSE SESSION
-- =========================================================
DROP TRIGGER IF EXISTS trg_enrolment_capacity;

DELIMITER //

CREATE TRIGGER trg_enrolment_capacity
BEFORE INSERT ON Enrolment
FOR EACH ROW
BEGIN
    DECLARE current_count INT;

    SELECT COUNT(*) INTO current_count
    FROM Enrolment
    WHERE course_id = NEW.course_id
      AND academic_session = NEW.academic_session;

    IF current_count >= 40 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Enrolment rejected: course has reached its maximum capacity of 40 students';
    END IF;
END //

DELIMITER ;

-- Verify trigger exists
SHOW TRIGGERS;


-- =========================================================
-- PART 4: TEST CAPACITY TRIGGER AND CLEAN UP
-- =========================================================
-- Create 40 temporary test students
SET SESSION cte_max_recursion_depth = 1000;

INSERT INTO Student (matric_no, full_name, dept_id)
WITH RECURSIVE seq(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 40
)
SELECT
    CONCAT('CAP', LPAD(n, 4, '0')),
    CONCAT('Capacity Test ', n),
    1
FROM seq;

-- Fill course 3 to 40 students for the 2026/2027 session
SET @needed = 40 - (
    SELECT COUNT(*)
    FROM Enrolment
    WHERE course_id = 3
      AND academic_session = '2026/2027'
);

PREPARE fill FROM
    'INSERT INTO Enrolment (student_id, course_id, academic_session)
     SELECT student_id, 3, ''2026/2027''
     FROM Student
     WHERE matric_no LIKE ''CAP%''
     ORDER BY student_id
     LIMIT ?';

EXECUTE fill USING @needed;
DEALLOCATE PREPARE fill;

-- Verify the course count is 40
SELECT COUNT(*) AS students_in_course_3
FROM Enrolment
WHERE course_id = 3
  AND academic_session = '2026/2027';

-- Attempt the 41st enrolment; expected to be rejected by the trigger.
-- This is intentionally an error for the capacity test.
CALL enroll_student(
    (SELECT student_id FROM Student WHERE matric_no = 'CAP0040'),
    3
);

-- Remove temporary enrolments and students
SET SQL_SAFE_UPDATES = 0;

DELETE FROM Enrolment
WHERE student_id IN (
    SELECT student_id
    FROM Student
    WHERE matric_no LIKE 'CAP%'
);

DELETE FROM Student
WHERE matric_no LIKE 'CAP%';

SET SQL_SAFE_UPDATES = 1;

-- Verify cleanup: expected result is 0
SELECT COUNT(*) AS remaining_temp_students
FROM Student
WHERE matric_no LIKE 'CAP%';
