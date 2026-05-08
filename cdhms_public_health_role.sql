-- Switch context to the Public Health Analyst
USE US_Centralized_Health_DB;
SET ROLE 'cdhms_public_health_role';

-- ✅ SUCCESS TEST: Query regional disease trends for patients who opted into research
SELECT Month, State, Diagnosis_Description, Case_Count 
FROM View_Public_Health_Trends 
WHERE ICD_Code = 'E11.9'; -- Querying for Type Diabeties   trends

-- ❌ FAILURE TEST: Attempt to see the names of the people in those trends (Denied)
SELECT First_Name, Last_Name FROM Patient;

-- ❌ FAILURE TEST: Attempt to see the raw encounter notes (Denied)
SELECT Clinical_Notes FROM Encounter;
