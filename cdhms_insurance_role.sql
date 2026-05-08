-- Switch context to the Insurance Auditor
USE US_Centralized_Health_DB;
SET ROLE 'cdhms_insurance_role';

-- ✅ SUCCESS TEST: Query the permitted view to validate a claim
-- (This view automatically masks the SSN and filters for active consent)
SELECT Masked_SSN, Provider_Name, Diagnosis_Description 
FROM View_Insurance_Validation 
WHERE Encounter_ID = 9001;

-- ❌ FAILURE TEST: Attempt to query the base Encounter table directly (Denied)
SELECT * FROM Encounter;

-- ❌ FAILURE TEST: Attempt to view patients who haven't granted insurance consent (Denied)
SELECT * FROM Patient;
