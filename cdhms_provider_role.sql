-- Switch context to the Provider

USE US_Centralized_Health_DB;
SET ROLE 'cdhms_provider_role';

-- ✅ SUCCESS TEST: Read patient demographic and clinical data
SELECT First_Name, Last_Name, DOB, Blood_Type 
FROM Patient 
WHERE Patient_ID = 10001;

-- ✅ SUCCESS TEST: Write a new clinical encounter note
INSERT INTO Encounter (Encounter_ID, Patient_ID, Provider_ID, Visit_Type, Clinical_Notes) 
VALUES (9999, 10001, 501, 'Routine', 'Patient reported mild headaches. Vitals normal.');

-- ❌ FAILURE TEST: Attempt to delete a patient record (Denied - No DELETE privileges)
DELETE FROM Patient WHERE Patient_ID = 10001;

-- ❌ FAILURE TEST: Attempt to view the Insurance auditing view (Denied)
SELECT * FROM View_Insurance_Validation;