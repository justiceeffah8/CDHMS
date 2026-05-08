-- ==============================================================================
-- CENTRALIZED-DECENTRALIZED HEALTH MANAGEMENT SYSTEM (CDHMS) — UPDATED SCHEMA
-- Authors  : Justice Yaw Effah & Brandon Ortiz
-- Updated  : Based on full CDHMS Project Proposal (PPTX) — March 2026
--
-- What changed from v1 and why:
--   + Master_Patient_Index    — Federated DB architecture requires a global MPI
--                               to link patient identities across local nodes
--                               without centralizing all records.
--   + Federated_Node          — Represents each local health-center database
--                               in the federation (the "decentralized" half).
--   + Interop_Mapping         — The "Interoperability Layer / Translator" from
--                               the proposal; maps local system codes to
--                               standard ICD codes to resolve fragmentation.
--   + Audit_Log               — "Break-Glass" access must be "heavily audited
--                               and flagged" per the proposal. Covers all roles.
--   + Patient_Consent         — Patients are the owners; they grant/revoke
--                               consent for specific providers or research use.
--   + Research_Consent        — Separate table for anonymous research opt-in
--                               (CDC aggregated access scenario).
--   + Provider_Specialty_Access — Supports ABAC: a GP cannot see psychiatric
--                                 notes unless granted specialty access.
--   + App_User                — Dedicated table handling all application layer
--                                 authentications and role bridging.
-- ==============================================================================

CREATE DATABASE IF NOT EXISTS US_Centralized_Health_DB;
USE US_Centralized_Health_DB;

-- ==============================================================================
-- SECTION 1 — FEDERATED ARCHITECTURE TABLES
-- ==============================================================================

CREATE TABLE Federated_Node (
    Node_ID        INT          PRIMARY KEY,
    Node_Name      VARCHAR(100) NOT NULL,
    Node_Type      VARCHAR(10)  NOT NULL CHECK (Node_Type IN ('Public', 'Private')),
    State          VARCHAR(2)   NOT NULL,
    Address        VARCHAR(255),
    API_Endpoint   VARCHAR(255),           
    Is_Active      BOOLEAN      NOT NULL DEFAULT TRUE,
    Joined_Date    DATE         NOT NULL DEFAULT (CURRENT_DATE)
);

CREATE TABLE Master_Patient_Index (
    MPI_ID          INT         PRIMARY KEY AUTO_INCREMENT,
    Global_Patient_ID INT       NOT NULL UNIQUE,   
    Node_ID         INT         NOT NULL,           
    Local_Patient_ID VARCHAR(50) NOT NULL,          
    Match_Confidence DECIMAL(5,2) CHECK (Match_Confidence BETWEEN 0 AND 100),
    Linked_Date     DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (Node_ID, Local_Patient_ID)
);

-- ==============================================================================
-- SECTION 2 — CORE CLINICAL TABLES 
-- ==============================================================================

CREATE TABLE Patient (
    Patient_ID   INT         PRIMARY KEY,
    SSN          VARCHAR(11) UNIQUE NOT NULL,
    First_Name   VARCHAR(50) NOT NULL,
    Last_Name    VARCHAR(50) NOT NULL,
    DOB          DATE        NOT NULL,
    Blood_Type   VARCHAR(3)  CHECK (Blood_Type IN ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
    Primary_Node_ID INT,
    Created_At   DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE Health_Center (
    Center_ID    INT          PRIMARY KEY,
    Node_ID      INT          NOT NULL,    
    Name         VARCHAR(100) NOT NULL,
    Center_Type  VARCHAR(10)  CHECK (Center_Type IN ('Public', 'Private')),
    State        VARCHAR(2)   NOT NULL,
    Address      VARCHAR(255)
);

CREATE TABLE Provider (
    Provider_ID  INT          PRIMARY KEY,
    Name         VARCHAR(100) NOT NULL,
    Specialty    VARCHAR(50),
    License_No   VARCHAR(50)  UNIQUE,
    Center_ID    INT          NOT NULL,
    Is_Active    BOOLEAN      NOT NULL DEFAULT TRUE,
    FOREIGN KEY (Center_ID) REFERENCES Health_Center(Center_ID)
);

CREATE TABLE Diagnosis_Ref (
    ICD_Code     VARCHAR(10)  PRIMARY KEY,
    Description  VARCHAR(255) NOT NULL,
    Risk_Level   VARCHAR(20)  CHECK (Risk_Level IN ('Low', 'Moderate', 'High', 'Critical'))
);

CREATE TABLE Encounter (
    Encounter_ID    INT         PRIMARY KEY,
    Patient_ID      INT         NOT NULL,
    Provider_ID     INT         NOT NULL,
    Date_Time       DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Visit_Type      VARCHAR(20) NOT NULL CHECK (Visit_Type IN ('Emergency', 'Routine', 'Specialist')),
    Clinical_Notes  TEXT,
    Is_Emergency_Pull BOOLEAN   NOT NULL DEFAULT FALSE,
    Source_Node_ID  INT,                  
    FOREIGN KEY (Patient_ID)  REFERENCES Patient(Patient_ID),
    FOREIGN KEY (Provider_ID) REFERENCES Provider(Provider_ID)
);

CREATE TABLE Encounter_Diagnosis (
    Entry_ID        INT         PRIMARY KEY,
    Encounter_ID    INT         NOT NULL,
    ICD_Code        VARCHAR(10) NOT NULL,
    Severity_Notes  VARCHAR(255),
    FOREIGN KEY (Encounter_ID) REFERENCES Encounter(Encounter_ID),
    FOREIGN KEY (ICD_Code)     REFERENCES Diagnosis_Ref(ICD_Code)
);

-- ==============================================================================
-- SECTION 3 — INTEROPERABILITY LAYER
-- ==============================================================================

CREATE TABLE Interop_Mapping (
    Mapping_ID      INT         PRIMARY KEY AUTO_INCREMENT,
    Node_ID         INT         NOT NULL,    
    Local_Code      VARCHAR(50) NOT NULL,    
    Local_Code_System VARCHAR(30) CHECK (Local_Code_System IN ('SNOMED-CT', 'CPT', 'LOINC', 'NDC', 'LOCAL', 'HL7-FHIR')),
    Standard_ICD    VARCHAR(10) NOT NULL,    
    Description     VARCHAR(255),
    Mapped_By       VARCHAR(100),
    Mapped_At       DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (Node_ID, Local_Code, Local_Code_System),
    FOREIGN KEY (Standard_ICD) REFERENCES Diagnosis_Ref(ICD_Code)
);

-- ==============================================================================
-- SECTION 4 — AUDIT & BREAK-GLASS LOGGING
-- ==============================================================================

CREATE TABLE Audit_Log (
    Log_ID          BIGINT      PRIMARY KEY AUTO_INCREMENT,
    DB_User         VARCHAR(100) NOT NULL,   
    Role_Used       VARCHAR(50),             
    Action_Type     VARCHAR(20) NOT NULL CHECK (Action_Type IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'BREAK_GLASS', 'CONSENT_CHANGE', 'LOGIN', 'EXPORT')),
    Target_Table    VARCHAR(100),
    Target_Record_ID VARCHAR(50),            
    Access_Reason   TEXT,                    
    Is_Break_Glass  BOOLEAN     NOT NULL DEFAULT FALSE,
    IP_Address      VARCHAR(45),
    Logged_At       DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE Break_Glass_Event (
    Event_ID        INT         PRIMARY KEY AUTO_INCREMENT,
    Log_ID          BIGINT      NOT NULL UNIQUE,   
    Emergency_Provider_ID INT  NOT NULL,
    Patient_ID      INT         NOT NULL,
    Justification   TEXT        NOT NULL,
    Override_Start  DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Override_End    DATETIME,                       
    Reviewed_By     VARCHAR(100),                  
    Review_Notes    TEXT,
    FOREIGN KEY (Log_ID)              REFERENCES Audit_Log(Log_ID),
    FOREIGN KEY (Emergency_Provider_ID) REFERENCES Provider(Provider_ID),
    FOREIGN KEY (Patient_ID)          REFERENCES Patient(Patient_ID)
);

-- ==============================================================================
-- SECTION 5 — PATIENT CONSENT & OWNERSHIP
-- ==============================================================================

CREATE TABLE Patient_Consent (
    Consent_ID      INT         PRIMARY KEY AUTO_INCREMENT,
    Patient_ID      INT         NOT NULL,
    Grantee_Provider_ID  INT,                     
    Grantee_Role    VARCHAR(50) CHECK (Grantee_Role IN ('cdhms_provider_role', 'cdhms_insurance_role', 'cdhms_public_health_role', 'cdhms_emergency_role')),
    Access_Scope    VARCHAR(30) NOT NULL CHECK (Access_Scope IN ('FULL', 'CLINICAL_NOTES', 'DIAGNOSES', 'ENCOUNTERS_ONLY', 'RESEARCH_ANONYMIZED')),
    Consent_Status  VARCHAR(10) NOT NULL CHECK (Consent_Status IN ('GRANTED', 'REVOKED', 'PENDING')),
    Valid_From      DATE        NOT NULL DEFAULT (CURRENT_DATE),
    Valid_Until     DATE,                          
    Granted_Via     VARCHAR(20) NOT NULL CHECK (Granted_Via IN ('PATIENT_APP', 'PROVIDER_PORTAL', 'PAPER_FORM', 'BREAK_GLASS')),
    FOREIGN KEY (Patient_ID)           REFERENCES Patient(Patient_ID),
    FOREIGN KEY (Grantee_Provider_ID)  REFERENCES Provider(Provider_ID)
);

CREATE TABLE Research_Consent (
    Consent_ID      INT         PRIMARY KEY AUTO_INCREMENT,
    Patient_ID      INT         NOT NULL UNIQUE,
    Opted_In        BOOLEAN     NOT NULL DEFAULT FALSE,
    Opted_In_At     DATETIME,
    Opted_Out_At    DATETIME,
    FOREIGN KEY (Patient_ID) REFERENCES Patient(Patient_ID)
);

-- ==============================================================================
-- SECTION 6 — ATTRIBUTE-BASED ACCESS CONTROL (ABAC) SUPPORT
-- ==============================================================================

CREATE TABLE Provider_Specialty_Access (
    Grant_ID        INT         PRIMARY KEY AUTO_INCREMENT,
    Provider_ID     INT         NOT NULL,
    Permitted_Specialty VARCHAR(50) NOT NULL,  
    Granted_By      VARCHAR(100),
    Granted_At      DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (Provider_ID, Permitted_Specialty),
    FOREIGN KEY (Provider_ID) REFERENCES Provider(Provider_ID)
);


-- ==============================================================================
-- SECTION 7 — APP AUTHENTICATION
-- ==============================================================================

CREATE TABLE App_User (
    User_ID       INT          PRIMARY KEY AUTO_INCREMENT,
    Username      VARCHAR(50)  UNIQUE NOT NULL,
    Password_Hash VARCHAR(255) NOT NULL,
    Role          VARCHAR(20)  NOT NULL,
    Entity_ID     INT,
    Display_Name  VARCHAR(100)
);

-- ==============================================================================
-- SECTION 8 — VIEWS
-- ==============================================================================

CREATE OR REPLACE VIEW View_Public_Health_Trends AS
SELECT
    DATE_FORMAT(e.Date_Time, '%Y-%m') AS Month,
    e.Visit_Type, hc.State, hc.Center_Type, fn.Node_Type   AS Node_Type,
    ed.ICD_Code, dr.Description AS Diagnosis_Description, dr.Risk_Level, COUNT(*) AS Case_Count
FROM Encounter e
JOIN Encounter_Diagnosis ed ON e.Encounter_ID = ed.Encounter_ID
JOIN Provider   p  ON e.Provider_ID  = p.Provider_ID
JOIN Health_Center hc ON p.Center_ID = hc.Center_ID
JOIN Federated_Node fn ON hc.Node_ID = fn.Node_ID
JOIN Diagnosis_Ref dr  ON ed.ICD_Code = dr.ICD_Code
JOIN Research_Consent rc ON e.Patient_ID = rc.Patient_ID AND rc.Opted_In = TRUE
GROUP BY Month, e.Visit_Type, hc.State, hc.Center_Type, fn.Node_Type, ed.ICD_Code, dr.Description, dr.Risk_Level;


CREATE OR REPLACE VIEW View_Insurance_Validation AS
SELECT
    e.Encounter_ID, e.Patient_ID, p.First_Name, p.Last_Name,
    prov.Name      AS Provider_Name, prov.Specialty,
    hc.State       AS Service_State,
    e.Date_Time, e.Visit_Type, ed.ICD_Code, dr.Description AS Diagnosis_Description
FROM Encounter e
JOIN Patient       p   ON e.Patient_ID    = p.Patient_ID
JOIN Provider      prov ON e.Provider_ID  = prov.Provider_ID
JOIN Health_Center hc  ON prov.Center_ID  = hc.Center_ID
JOIN Encounter_Diagnosis ed ON e.Encounter_ID = ed.Encounter_ID
JOIN Diagnosis_Ref dr  ON ed.ICD_Code     = dr.ICD_Code
JOIN Patient_Consent pc
     ON pc.Patient_ID      = e.Patient_ID
    AND pc.Grantee_Role    = 'cdhms_insurance_role'
    AND pc.Consent_Status  = 'GRANTED'
    AND (pc.Valid_Until IS NULL OR pc.Valid_Until >= CURRENT_DATE);


CREATE OR REPLACE VIEW View_Patient_Own_Records AS
SELECT
    e.Encounter_ID, e.Date_Time, e.Visit_Type, e.Clinical_Notes,
    prov.Name      AS Provider_Name, prov.Specialty,
    hc.Name        AS Health_Center_Name, hc.State,
    ed.ICD_Code, dr.Description AS Diagnosis_Description,
    ed.Severity_Notes, e.Is_Emergency_Pull
FROM Encounter e
JOIN Provider      prov ON e.Provider_ID  = prov.Provider_ID
JOIN Health_Center hc  ON prov.Center_ID  = hc.Center_ID
JOIN Encounter_Diagnosis ed ON e.Encounter_ID = ed.Encounter_ID
JOIN Diagnosis_Ref dr  ON ed.ICD_Code     = dr.ICD_Code;


CREATE OR REPLACE VIEW View_Patient_Access_Log AS
SELECT
    al.Logged_At, al.DB_User AS Accessed_By, al.Role_Used,
    al.Action_Type, al.Is_Break_Glass, al.Access_Reason
FROM Audit_Log al
WHERE al.Target_Table IN ('Encounter', 'Patient', 'Encounter_Diagnosis');


-- ==============================================================================
-- SECTION 9 — MOCK DATA
-- ==============================================================================

INSERT INTO Federated_Node (Node_ID, Node_Name, Node_Type, State, Address, API_Endpoint, Is_Active, Joined_Date) VALUES
(1, 'Texas Health Federation Node',    'Private', 'TX', '100 Lone Star Pkwy, Austin, TX',  'https://tx-node.cdhms.health/fhir', TRUE, '2024-01-15'),
(2, 'New York Public Health Network',  'Public',  'NY', '200 Empire State Ave, New York, NY','https://ny-node.cdhms.health/fhir', TRUE, '2024-02-20');

INSERT INTO Health_Center (Center_ID, Node_ID, Name, Center_Type, State, Address) VALUES
(101, 1, 'Texas Lone Star Private Clinic',  'Private', 'TX', '123 Austin Blvd, Austin, TX'),
(102, 2, 'New York City General Hospital',  'Public',  'NY', '456 Broadway, New York, NY');

INSERT INTO Diagnosis_Ref (ICD_Code, Description, Risk_Level) VALUES
('E11.9',  'Type 2 Diabetes Mellitus without complications',    'Moderate'),
('I10',    'Essential (primary) hypertension',                   'Moderate'),
('U07.1',  'COVID-19',                                           'High'),
('T78.40', 'Allergy, unspecified (e.g., Penicillin)',            'High'),
('F32.1',  'Major depressive disorder, single episode, moderate','Moderate');

INSERT INTO Patient (Patient_ID, SSN, First_Name, Last_Name, DOB, Blood_Type, Primary_Node_ID) VALUES
(10001, '123-45-6789', 'John', 'Doe',   '1985-06-15', 'O+', 1),
(10002, '987-65-4321', 'Jane', 'Smith', '1990-11-22', 'A-', 2);

INSERT INTO Master_Patient_Index (Global_Patient_ID, Node_ID, Local_Patient_ID, Match_Confidence) VALUES
(10001, 1, 'TX-PAT-00234', 99.80),  
(10003, 2, 'NY-PAT-08871', 97.40),  
(10002, 2, 'NY-PAT-00155', 99.90);  

INSERT INTO Provider (Provider_ID, Name, Specialty, License_No, Center_ID, Is_Active) VALUES
(501, 'Dr. Sarah Jenkins', 'General Practice', 'TX-GP-10501', 101, TRUE),
(502, 'Dr. Michael Chen',  'Emergency Medicine','NY-EM-20502', 102, TRUE);

INSERT INTO Provider_Specialty_Access (Provider_ID, Permitted_Specialty, Granted_By) VALUES
(501, 'General Practice', 'cdhms_admin'),
(502, 'Emergency Medicine', 'cdhms_admin'),
(502, 'General Practice',   'cdhms_admin');  

INSERT INTO Encounter (Encounter_ID, Patient_ID, Provider_ID, Date_Time, Visit_Type, Clinical_Notes, Is_Emergency_Pull, Source_Node_ID) VALUES
(9001, 10001, 501, '2025-10-10 09:30:00', 'Routine', 'Patient reported mild fatigue. Prescribed Metformin. Noted severe Penicillin allergy.', FALSE, 1),
(9002, 10001, 502, '2026-02-24 14:15:00', 'Emergency', 'Patient arrived via EMS with respiratory distress. Testing for COVID-19. TX record pulled via Emergency Pull Mechanism.', TRUE, 2);   

INSERT INTO Encounter_Diagnosis (Entry_ID, Encounter_ID, ICD_Code, Severity_Notes) VALUES
(1, 9001, 'E11.9',  'Stable, managing with diet and medication'),
(2, 9001, 'T78.40', 'Anaphylactic reaction to Penicillin'),
(3, 9002, 'U07.1',  'Acute respiratory symptoms, admitted to ICU');

INSERT INTO Interop_Mapping (Node_ID, Local_Code, Local_Code_System, Standard_ICD, Description, Mapped_By) VALUES
(1, '73211009', 'SNOMED-CT', 'E11.9',  'Diabetes mellitus (SNOMED) → ICD E11.9', 'interop_service'),
(1, '372687004','SNOMED-CT', 'T78.40', 'Penicillin allergy (SNOMED) → ICD T78.40', 'interop_service'),
(2, '840539006','SNOMED-CT', 'U07.1',  'COVID-19 (SNOMED) → ICD U07.1',            'interop_service');

INSERT INTO Patient_Consent (Patient_ID, Grantee_Provider_ID, Grantee_Role, Access_Scope, Consent_Status, Valid_From, Granted_Via) VALUES
(10001, 501,  NULL,                     'FULL',              'GRANTED', '2025-01-01', 'PATIENT_APP'),
(10001, NULL, 'cdhms_insurance_role',   'ENCOUNTERS_ONLY',   'GRANTED', '2025-01-01', 'PAPER_FORM'),
(10001, NULL, 'cdhms_public_health_role','RESEARCH_ANONYMIZED','GRANTED','2025-01-01', 'PATIENT_APP'),
(10002, 502,  NULL,                     'CLINICAL_NOTES',    'GRANTED', '2025-06-01', 'PATIENT_APP'),
(10002, NULL, 'cdhms_insurance_role',   'ENCOUNTERS_ONLY',   'REVOKED', '2025-06-01', 'PATIENT_APP');

INSERT INTO Research_Consent (Patient_ID, Opted_In, Opted_In_At) VALUES
(10001, TRUE,  '2025-01-01 08:00:00'),
(10002, FALSE, NULL);

-- Placeholder password hash entries. Start app.py for proper Flask Werkzeug generation. 
INSERT INTO App_User (Username, Password_Hash, Role, Entity_ID, Display_Name) VALUES
('provider_501', 'placeholder_hash_run_setup_route', 'Provider', 501, 'Dr. Sarah Jenkins'),
('provider_502', 'placeholder_hash_run_setup_route', 'Emergency', 502, 'Dr. Michael Chen'),
('provider_503', 'placeholder_hash_run_setup_route', 'Provider', 503, 'Dr. Emily White'),
('cdc_admin',    'placeholder_hash_run_setup_route', 'Public_Health', NULL, 'CDC Analyst'),
('aetna_audit',  'placeholder_hash_run_setup_route', 'Insurance', NULL, 'Aetna Auditor'),
('patient_10001','placeholder_hash_run_setup_route', 'Patient', 10001, 'John Doe');

INSERT INTO Audit_Log (DB_User, Role_Used, Action_Type, Target_Table, Target_Record_ID, Access_Reason, Is_Break_Glass, IP_Address) VALUES
('dr_sarah_gp',    'cdhms_provider_role',       'SELECT',      'Encounter', '9001', 'Routine follow-up',          FALSE, '10.0.1.22'),
('dr_michael_er',  'cdhms_emergency_role',       'BREAK_GLASS', 'Patient',   '10001','Emergency: respiratory distress — pulled TX records', TRUE, '10.0.2.15'),
('cdc_analyst_01', 'cdhms_public_health_role',   'SELECT',      'View_Public_Health_Trends', NULL, 'Flu season trend query', FALSE, '203.0.113.5'),
('aetna_auditor',  'cdhms_insurance_role',       'SELECT',      'View_Insurance_Validation','9001','Claim #INS-2025-4421 verification', FALSE, '198.51.100.8');

INSERT INTO Break_Glass_Event (Log_ID, Emergency_Provider_ID, Patient_ID, Justification, Override_Start, Override_End) VALUES
(2, 502, 10001, 'Patient (John Doe, ID 10001) arrived via EMS with acute respiratory distress. Required full history including TX allergy records to avoid contraindicated medications.', '2026-02-24 14:15:00', '2026-02-24 18:00:00');

-- ==============================================================================
-- SECTION 10 — ROLE-BASED ACCESS CONTROL (RBAC)
-- ==============================================================================

CREATE ROLE IF NOT EXISTS 'cdhms_emergency_role';
CREATE ROLE IF NOT EXISTS 'cdhms_provider_role';
CREATE ROLE IF NOT EXISTS 'cdhms_public_health_role';
CREATE ROLE IF NOT EXISTS 'cdhms_insurance_role';
CREATE ROLE IF NOT EXISTS 'cdhms_patient_role';
CREATE ROLE IF NOT EXISTS 'cdhms_dba_role';

GRANT ALL PRIVILEGES ON US_Centralized_Health_DB.* TO 'cdhms_dba_role';

GRANT SELECT  ON US_Centralized_Health_DB.* TO 'cdhms_emergency_role';
GRANT INSERT  ON US_Centralized_Health_DB.Audit_Log  TO 'cdhms_emergency_role';
GRANT INSERT  ON US_Centralized_Health_DB.Break_Glass_Event TO 'cdhms_emergency_role';

GRANT SELECT, INSERT, UPDATE ON US_Centralized_Health_DB.Encounter           TO 'cdhms_provider_role';
GRANT SELECT, INSERT, UPDATE ON US_Centralized_Health_DB.Encounter_Diagnosis TO 'cdhms_provider_role';
GRANT SELECT ON US_Centralized_Health_DB.Patient                             TO 'cdhms_provider_role';
GRANT SELECT ON US_Centralized_Health_DB.Diagnosis_Ref                       TO 'cdhms_provider_role';
GRANT SELECT ON US_Centralized_Health_DB.Patient_Consent                     TO 'cdhms_provider_role';
GRANT SELECT ON US_Centralized_Health_DB.Provider_Specialty_Access           TO 'cdhms_provider_role';
GRANT INSERT ON US_Centralized_Health_DB.Audit_Log                           TO 'cdhms_provider_role';

GRANT SELECT ON US_Centralized_Health_DB.View_Public_Health_Trends           TO 'cdhms_public_health_role';
GRANT INSERT ON US_Centralized_Health_DB.Audit_Log                           TO 'cdhms_public_health_role';

GRANT SELECT ON US_Centralized_Health_DB.View_Insurance_Validation           TO 'cdhms_insurance_role';
GRANT INSERT ON US_Centralized_Health_DB.Audit_Log                           TO 'cdhms_insurance_role';

GRANT SELECT ON US_Centralized_Health_DB.View_Patient_Own_Records            TO 'cdhms_patient_role';
GRANT SELECT ON US_Centralized_Health_DB.View_Patient_Access_Log             TO 'cdhms_patient_role';
GRANT SELECT, INSERT, UPDATE ON US_Centralized_Health_DB.Patient_Consent     TO 'cdhms_patient_role';
GRANT SELECT, UPDATE ON US_Centralized_Health_DB.Research_Consent            TO 'cdhms_patient_role';

CREATE USER IF NOT EXISTS 'dr_michael_er'@'localhost'  IDENTIFIED BY 'PasswordER123!';
CREATE USER IF NOT EXISTS 'dr_sarah_gp'@'localhost'    IDENTIFIED BY 'PasswordGP123!';
CREATE USER IF NOT EXISTS 'cdc_analyst_01'@'localhost' IDENTIFIED BY 'PasswordCDC123!';
CREATE USER IF NOT EXISTS 'aetna_auditor'@'localhost'  IDENTIFIED BY 'PasswordINS123!';
CREATE USER IF NOT EXISTS 'patient_jdoe'@'localhost'   IDENTIFIED BY 'PasswordPAT123!';
CREATE USER IF NOT EXISTS 'cdhms_dba'@'localhost'      IDENTIFIED BY 'PasswordDBA123!';

GRANT 'cdhms_emergency_role'    TO 'dr_michael_er'@'localhost';
GRANT 'cdhms_provider_role'     TO 'dr_sarah_gp'@'localhost';
GRANT 'cdhms_public_health_role' TO 'cdc_analyst_01'@'localhost';
GRANT 'cdhms_insurance_role'    TO 'aetna_auditor'@'localhost';
GRANT 'cdhms_patient_role'      TO 'patient_jdoe'@'localhost';
GRANT 'cdhms_dba_role'          TO 'cdhms_dba'@'localhost';

SET DEFAULT ROLE 'cdhms_emergency_role'     TO 'dr_michael_er'@'localhost';
SET DEFAULT ROLE 'cdhms_provider_role'      TO 'dr_sarah_gp'@'localhost';
SET DEFAULT ROLE 'cdhms_public_health_role' TO 'cdc_analyst_01'@'localhost';
SET DEFAULT ROLE 'cdhms_insurance_role'     TO 'aetna_auditor'@'localhost';
SET DEFAULT ROLE 'cdhms_patient_role'       TO 'patient_jdoe'@'localhost';
SET DEFAULT ROLE 'cdhms_dba_role'           TO 'cdhms_dba'@'localhost';

FLUSH PRIVILEGES;