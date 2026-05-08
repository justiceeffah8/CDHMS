-- Switch context to the Database Administrator
USE US_Centralized_Health_DB;
SET ROLE 'cdhms_dba_role';

-- ✅ SUCCESS TEST: Add a brand new node to the national network
INSERT INTO Federated_Node (Node_ID, Node_Name, Node_Type, State, Address) 
VALUES (6, 'Washington Pacific Health Grid', 'Public', 'WA', '101 Rainier Ave, Seattle, WA');

-- ✅ SUCCESS TEST: Grant a new specialty access clearance to a provider
INSERT INTO Provider_Specialty_Access (Provider_ID, Permitted_Specialty, Granted_By) 
VALUES (501, 'Internal Medicine', 'cdhms_dba');

-- ✅ SUCCESS TEST: Review the raw Audit Log to monitor system security
-- (Including tracking exactly who used the Break-Glass protocol)
SELECT Log_ID, DB_User, Action_Type, Target_Table, Is_Break_Glass, Logged_At 
FROM Audit_Log 
ORDER BY Logged_At DESC;

-- ✅ SUCCESS TEST: Perform a hard delete to fix a data error 
-- (E.g., removing a flawed interoperability mapping rule)
DELETE FROM Interoperability_Mapping 
WHERE Mapping_ID = 6;

-- ✅ SUCCESS TEST: Update an application user's role or password hash
UPDATE App_User 
SET Role = 'Admin_Super' 
WHERE Username = 'provider_501';
