-- Switch context to the ER Doctor

USE US_Centralized_Health_DB;
SET ROLE 'cdhms_emergency_role';

-- ✅ SUCCESS TEST: Perform an emergency "Break-Glass" read on the master patient table
SELECT SSN, First_Name, Last_Name 
FROM Patient 
WHERE Patient_ID = 10016;

-- ✅ SUCCESS TEST: Log the mandatory justification for the break-glass action
-- STEP 1: Log the actual access in the Audit_Log first
INSERT INTO Audit_Log (DB_User, Role_Used, Action_Type, Target_Table, Target_Record_ID, Is_Break_Glass, IP_Address) 
VALUES ('dr_michael_er', 'cdhms_emergency_role', 'BREAK_GLASS', 'Patient', '10016', TRUE, '10.0.5.55');

-- STEP 2: Use LAST_INSERT_ID() to safely link the justification to the newly created log entry
INSERT INTO Break_Glass_Event (Log_ID, Provider_ID, Patient_ID, Justification)
VALUES (LAST_INSERT_ID(), 502, 10016, 'Patient unconscious, immediate allergy history required.');

-- ❌ FAILURE TEST: Attempt to alter another doctor's clinical notes (Denied - No UPDATE privileges on Encounter)
UPDATE Encounter 
SET Clinical_Notes = 'Changed my mind about this diagnosis' 
WHERE Encounter_ID = 9001;