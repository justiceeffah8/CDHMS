-- Step 1: Switch context to John Doe's database user/role
USE US_Centralized_Health_DB;
SET ROLE 'cdhms_patient_role';

-- ✅ SUCCESS TEST: John checks his own medical history
-- (In the application layer, this view is automatically filtered so he only sees his own rows)
SELECT Date_Time, Provider_Name, Diagnosis_Description
FROM View_Patient_Own_Records
WHERE Patient_ID = 10001;

-- ✅ SUCCESS TEST: John audits who has been looking at his file
-- He wants to see if the ER doctor logged a reason for breaking glass
SELECT Target_Record_ID, Accessed_By, Action_Type, Is_Break_Glass, Access_Reason, Logged_At
FROM View_Patient_Access_Log
where Target_Record_ID= 10001;

-- ✅ SUCCESS TEST: John revokes his insurance company's access
-- He decides he no longer wants 'cdhms_insurance_role' to see his encounters
UPDATE Patient_Consent 
SET Consent_Status = 'REVOKED' 
WHERE Patient_ID = 10001 AND Grantee_Role = 'cdhms_insurance_role';

-- ✅ SUCCESS TEST: John opts out of public health research sharing
UPDATE Research_Consent 
SET Opted_In = FALSE, Opted_Out_At = CURRENT_TIMESTAMP 
WHERE Patient_ID = 10001;

-- ❌ FAILURE TEST: John tries to rewrite his medical history (Denied)
-- Even though it is his own record, patients cannot UPDATE the Encounter table.
UPDATE Encounter 
SET Clinical_Notes = 'Patient is perfectly healthy and requires no medication.' 
WHERE Patient_ID = 10001 AND Encounter_ID = 9001;

-- ❌ FAILURE TEST: John tries to peek at the master patient list (Denied)
-- Patients are only granted SELECT on specific views, not the base tables.
SELECT First_Name, Last_Name, SSN FROM Patient;

