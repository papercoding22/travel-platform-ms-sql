# Travel Platform Database — SQL Server Learning Roadmap

I'll act as your SQL Server Database Architect + Mentor throughout this journey. Here's your complete, structured roadmap.

---

## 🗺️ Big Picture: 5 Phases

| Phase | Focus | Duration |
|-------|-------|----------|
| 1 | Foundations & Core Schema | Week 1–2 |
| 2 | Relationships, Constraints & Normalization | Week 2–3 |
| 3 | Indexes, Views & Stored Procedures | Week 3–4 |
| 4 | Transactions, Performance & Query Optimization | Week 4–5 |
| 5 | Advanced Features & Production Hardening | Week 5–6 |

---

## Phase 1 — Foundations & Core Schema

### 🧠 Concepts You'll Learn
- SQL Server architecture (databases, schemas, filegroups)
- Data types: `NVARCHAR`, `INT`, `BIT`, `DATETIME2`, `UNIQUEIDENTIFIER`
- `IDENTITY` vs sequences
- Primary keys, `NOT NULL`, `DEFAULT`
- `CREATE DATABASE`, `CREATE SCHEMA`, `CREATE TABLE`

### Why it matters
Every performance problem, every data integrity bug, every scaling issue traces back to schema design decisions made on day one. Getting this right is foundational.

---

### Task 1.1 — Create the Database & Schemas (30 min)

**Concept:** SQL Server uses *schemas* as namespaces within a database. You'll separate concerns cleanly — users, locations, trips — instead of dumping everything into `dbo`.

```sql
-- Create the database
CREATE DATABASE TravelPlatform
ON PRIMARY (
    NAME = TravelPlatform_Data,
    FILENAME = 'C:\SQLData\TravelPlatform.mdf',
    SIZE = 256MB,
    MAXSIZE = UNLIMITED,
    FILEGROWTH = 64MB
)
LOG ON (
    NAME = TravelPlatform_Log,
    FILENAME = 'C:\SQLData\TravelPlatform.ldf',
    SIZE = 64MB,
    FILEGROWTH = 32MB
);
GO

USE TravelPlatform;
GO

-- Schemas = logical namespaces (like folders)
CREATE SCHEMA auth;   -- authentication & users
CREATE SCHEMA geo;    -- countries, provinces, cities
CREATE SCHEMA trip;   -- trip plans, days, items
CREATE SCHEMA social; -- friends, participants
CREATE SCHEMA content;-- places, activities, services
GO
```

> **vs PostgreSQL:** SQL Server schemas are similar, but PostgreSQL uses `search_path` to resolve unqualified names. In SQL Server, always qualify with `schema.table`.

---

### Task 1.2 — Design the User Table (45 min)

**Concept:** `IDENTITY` for surrogate keys, `NVARCHAR` for Unicode support (critical for a travel platform with international names), `DATETIME2` for precision timestamps.

```sql
CREATE TABLE auth.Users (
    -- Surrogate PK using IDENTITY
    UserID        INT             NOT NULL IDENTITY(1,1),
    
    -- NVARCHAR = Unicode (handles Vietnamese, Arabic, Chinese names)
    Username      NVARCHAR(50)    NOT NULL,
    Email         NVARCHAR(255)   NOT NULL,
    PasswordHash  NVARCHAR(255)   NOT NULL,  -- never store plaintext!
    
    FirstName     NVARCHAR(100)   NULL,
    LastName      NVARCHAR(100)   NULL,
    Bio           NVARCHAR(1000)  NULL,
    AvatarUrl     NVARCHAR(500)   NULL,
    
    -- BIT = boolean in SQL Server (0/1)
    IsActive      BIT             NOT NULL DEFAULT 1,
    IsVerified    BIT             NOT NULL DEFAULT 0,
    
    -- DATETIME2 has nanosecond precision, timezone-aware alternative: DATETIMEOFFSET
    CreatedAt     DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt     DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    LastLoginAt   DATETIME2(7)    NULL,
    
    -- Constraints
    CONSTRAINT PK_Users PRIMARY KEY CLUSTERED (UserID),
    CONSTRAINT UQ_Users_Email    UNIQUE (Email),
    CONSTRAINT UQ_Users_Username UNIQUE (Username),
    CONSTRAINT CK_Users_Email    CHECK (Email LIKE '%_@_%._%'),
    CONSTRAINT CK_Users_Username CHECK (
        LEN(Username) >= 3 AND 
        Username NOT LIKE '% %'  -- no spaces in username
    )
);
GO
```

**Design Trade-offs:**
- `INT IDENTITY` vs `UNIQUEIDENTIFIER` (GUID): GUIDs are globally unique (great for distributed systems / replication) but cause index fragmentation and are 4× larger. For a single-server travel platform, `INT` is the right call. If you go global/distributed later, consider `NEWSEQUENTIALID()` — a SQL Server feature that generates sequential GUIDs, avoiding fragmentation.
- `DATETIME2` vs `DATETIMEOFFSET`: Use `DATETIMEOFFSET` if you need to store the user's timezone. For server-side UTC storage (best practice), `DATETIME2` with `SYSUTCDATETIME()` is cleaner.

> **vs PostgreSQL:** PostgreSQL uses `SERIAL` or `GENERATED ALWAYS AS IDENTITY`. SQL Server's `IDENTITY(seed, increment)` is equivalent. PostgreSQL has native `BOOLEAN`; SQL Server uses `BIT`.

---

### Task 1.3 — Soft Delete & Audit Pattern (30 min)

**Concept:** Never hard-delete user data in a production system. Introduce the soft delete pattern early.

```sql
-- Add soft delete to Users (ALTER TABLE)
ALTER TABLE auth.Users
    ADD DeletedAt DATETIME2(7) NULL;
GO

-- A "live" users view (you'll use this everywhere)
CREATE VIEW auth.ActiveUsers AS
    SELECT *
    FROM auth.Users
    WHERE DeletedAt IS NULL
      AND IsActive = 1;
GO

-- How to "delete" a user
UPDATE auth.Users
SET    DeletedAt = SYSUTCDATETIME(),
       IsActive  = 0
WHERE  UserID = 42;
```

> ⚠️ **Production Note:** Every query must now filter `WHERE DeletedAt IS NULL`. Forgetting this is a common bug. In Phase 3, you'll learn to enforce this via views and row-level security.

---

### Task 1.4 — User Profile Extension Table (30 min)

**Concept:** Vertical partitioning. Keep the hot, frequently-queried columns in `auth.Users`, and move rarely-accessed profile data to a separate table. This improves cache efficiency.

```sql
CREATE TABLE auth.UserProfiles (
    UserID          INT             NOT NULL,
    DateOfBirth     DATE            NULL,
    PhoneNumber     NVARCHAR(20)    NULL,
    CountryCode     CHAR(2)         NULL,   -- ISO 3166-1 alpha-2
    PreferredLang   CHAR(5)         NULL,   -- e.g., 'en-US', 'vi-VN'
    ProfileData     NVARCHAR(MAX)   NULL,   -- flexible JSON for extra fields
    
    CONSTRAINT PK_UserProfiles  PRIMARY KEY CLUSTERED (UserID),
    CONSTRAINT FK_UserProfiles_Users FOREIGN KEY (UserID)
        REFERENCES auth.Users(UserID)
        ON DELETE CASCADE
);
GO
```

> **SQL Server JSON tip:** `NVARCHAR(MAX)` with `JSON_VALUE()` / `JSON_QUERY()` / `OPENJSON()` lets you store semi-structured data without a separate NoSQL store. Use sparingly for truly variable fields.

---

### 📝 Phase 1 Exercises

```sql
-- Exercise 1: Insert a user and verify constraints
INSERT INTO auth.Users (Username, Email, PasswordHash, FirstName, LastName)
VALUES ('john_doe', 'john@example.com', 'hashed_pw_here', 'John', 'Doe');

-- Exercise 2: Try to break the email constraint (should fail)
INSERT INTO auth.Users (Username, Email, PasswordHash)
VALUES ('baduser', 'not-an-email', 'hash');

-- Exercise 3: Query the active users view
SELECT UserID, Username, Email, CreatedAt
FROM auth.ActiveUsers
ORDER BY CreatedAt DESC;

-- Exercise 4: Use INFORMATION_SCHEMA to inspect what you built
SELECT 
    COLUMN_NAME,
    DATA_TYPE,
    CHARACTER_MAXIMUM_LENGTH,
    IS_NULLABLE,
    COLUMN_DEFAULT
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'auth' AND TABLE_NAME = 'Users'
ORDER BY ORDINAL_POSITION;
```

---

## Phase 2 — Relationships, Constraints & Normalization

### 🧠 Concepts You'll Learn
- Foreign keys, referential integrity, cascade rules
- Junction tables (many-to-many)
- 1NF → 2NF → 3NF normalization
- `CHECK` constraints with functions
- Self-referencing relationships

---

### Task 2.1 — Location Hierarchy (45 min)

**Concept:** 3NF normalization. The hierarchy `Country → Province → City` is a classic denormalization trap. You'll build it correctly.

```sql
CREATE TABLE geo.Countries (
    CountryID     SMALLINT        NOT NULL IDENTITY(1,1),
    CountryCode   CHAR(2)         NOT NULL,  -- ISO 3166-1
    CountryName   NVARCHAR(100)   NOT NULL,
    FlagUrl       NVARCHAR(500)   NULL,
    IsActive      BIT             NOT NULL DEFAULT 1,
    
    CONSTRAINT PK_Countries PRIMARY KEY CLUSTERED (CountryID),
    CONSTRAINT UQ_Countries_Code UNIQUE (CountryCode)
);

CREATE TABLE geo.Provinces (
    ProvinceID    INT             NOT NULL IDENTITY(1,1),
    CountryID     SMALLINT        NOT NULL,
    ProvinceName  NVARCHAR(100)   NOT NULL,
    ProvinceCode  NVARCHAR(10)    NULL,
    
    CONSTRAINT PK_Provinces  PRIMARY KEY CLUSTERED (ProvinceID),
    CONSTRAINT FK_Provinces_Countries FOREIGN KEY (CountryID)
        REFERENCES geo.Countries(CountryID),
    CONSTRAINT UQ_Provinces_Name_Country UNIQUE (CountryID, ProvinceName)
);

CREATE TABLE geo.Cities (
    CityID        INT             NOT NULL IDENTITY(1,1),
    ProvinceID    INT             NOT NULL,
    CityName      NVARCHAR(100)   NOT NULL,
    Latitude      DECIMAL(9,6)    NULL,
    Longitude     DECIMAL(9,6)    NULL,
    Population    INT             NULL,
    TimeZone      NVARCHAR(50)    NULL,  -- e.g., 'Asia/Ho_Chi_Minh'
    
    CONSTRAINT PK_Cities  PRIMARY KEY CLUSTERED (CityID),
    CONSTRAINT FK_Cities_Provinces FOREIGN KEY (ProvinceID)
        REFERENCES geo.Provinces(ProvinceID),
    CONSTRAINT CK_Cities_Latitude  CHECK (Latitude  BETWEEN -90  AND 90),
    CONSTRAINT CK_Cities_Longitude CHECK (Longitude BETWEEN -180 AND 180)
);
GO
```

> **Normalization note:** A common mistake is storing `CountryName` in the `Cities` table "for convenience." This is a 2NF violation — country name is not dependent on `CityID`. Always join.

---

### Task 2.2 — Friendship (Self-Referencing Junction Table) (45 min)

**Concept:** Many-to-many self-join. The classic friendship problem. Design decisions here affect query complexity significantly.

```sql
CREATE TABLE social.Friendships (
    -- Enforce UserID1 < UserID2 to prevent (1→2) and (2→1) duplicates
    UserID1       INT             NOT NULL,
    UserID2       INT             NOT NULL,
    
    Status        NVARCHAR(20)    NOT NULL DEFAULT 'pending',
    -- pending → accepted → blocked
    
    RequestedByID INT             NOT NULL, -- who sent the request
    CreatedAt     DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt     DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    
    CONSTRAINT PK_Friendships PRIMARY KEY CLUSTERED (UserID1, UserID2),
    CONSTRAINT FK_Friendships_User1 FOREIGN KEY (UserID1)
        REFERENCES auth.Users(UserID),
    CONSTRAINT FK_Friendships_User2 FOREIGN KEY (UserID2)
        REFERENCES auth.Users(UserID),
    CONSTRAINT FK_Friendships_Requester FOREIGN KEY (RequestedByID)
        REFERENCES auth.Users(UserID),
    -- This is the key design decision: enforce ordering
    CONSTRAINT CK_Friendships_Order  CHECK (UserID1 < UserID2),
    CONSTRAINT CK_Friendships_Status CHECK (Status IN ('pending', 'accepted', 'blocked')),
    CONSTRAINT CK_Friendships_NoSelf  CHECK (UserID1 <> UserID2)
);
GO
```

**Querying friends (the tricky part):**
```sql
-- Get all accepted friends for UserID = 5
SELECT 
    CASE WHEN f.UserID1 = 5 THEN f.UserID2 ELSE f.UserID1 END AS FriendID,
    u.Username,
    u.FirstName,
    f.CreatedAt AS FriendsSince
FROM social.Friendships f
JOIN auth.Users u 
    ON u.UserID = CASE WHEN f.UserID1 = 5 THEN f.UserID2 ELSE f.UserID1 END
WHERE (f.UserID1 = 5 OR f.UserID2 = 5)
  AND f.Status = 'accepted'
  AND u.DeletedAt IS NULL;
```

> **Design Trade-off:** The `UserID1 < UserID2` constraint prevents duplicate rows but makes queries slightly more complex. The alternative (allowing both directions) doubles your rows and requires deduplication. The constraint approach is correct for production.

---

### Task 2.3 — Content Tables: Places, Activities, Services (60 min)

**Concept:** Inheritance modeling. Places, Activities, and Services share common attributes but have unique ones. You have three choices: Table Per Hierarchy (TPH), Table Per Type (TPT), or separate tables. Here we'll use a shared `content.Listings` base table.

```sql
-- Base listing table (shared attributes)
CREATE TABLE content.Listings (
    ListingID     INT             NOT NULL IDENTITY(1,1),
    ListingType   NVARCHAR(20)    NOT NULL, -- 'place', 'activity', 'service'
    CityID        INT             NOT NULL,
    Name          NVARCHAR(200)   NOT NULL,
    Description   NVARCHAR(MAX)   NULL,
    Address       NVARCHAR(500)   NULL,
    Latitude      DECIMAL(9,6)    NULL,
    Longitude     DECIMAL(9,6)    NULL,
    CoverImageUrl NVARCHAR(500)   NULL,
    IsPublished   BIT             NOT NULL DEFAULT 0,
    CreatedAt     DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    
    CONSTRAINT PK_Listings      PRIMARY KEY CLUSTERED (ListingID),
    CONSTRAINT FK_Listings_City FOREIGN KEY (CityID)
        REFERENCES geo.Cities(CityID),
    CONSTRAINT CK_Listings_Type CHECK (
        ListingType IN ('place', 'activity', 'service')
    )
);

-- Place-specific details
CREATE TABLE content.Places (
    ListingID     INT             NOT NULL,
    Category      NVARCHAR(50)    NULL, -- 'landmark', 'museum', 'nature'
    EntryFee      DECIMAL(10,2)   NULL,
    OpeningHours  NVARCHAR(200)   NULL,
    
    CONSTRAINT PK_Places    PRIMARY KEY CLUSTERED (ListingID),
    CONSTRAINT FK_Places_Listing FOREIGN KEY (ListingID)
        REFERENCES content.Listings(ListingID) ON DELETE CASCADE
);

-- Service-specific details (hotels, restaurants, etc.)
CREATE TABLE content.Services (
    ListingID       INT             NOT NULL,
    ServiceType     NVARCHAR(50)    NULL, -- 'hotel', 'restaurant', 'rental'
    PricePerUnit    DECIMAL(10,2)   NULL,
    PriceUnit       NVARCHAR(20)    NULL, -- 'night', 'person', 'day'
    BookingUrl      NVARCHAR(500)   NULL,
    ContactPhone    NVARCHAR(30)    NULL,
    
    CONSTRAINT PK_Services    PRIMARY KEY CLUSTERED (ListingID),
    CONSTRAINT FK_Services_Listing FOREIGN KEY (ListingID)
        REFERENCES content.Listings(ListingID) ON DELETE CASCADE
);
GO
```

---

### Task 2.4 — Trip Plan & Day Structure (60 min)

```sql
CREATE TABLE trip.TripPlans (
    TripID          INT             NOT NULL IDENTITY(1,1),
    OwnerUserID     INT             NOT NULL,
    Title           NVARCHAR(200)   NOT NULL,
    Description     NVARCHAR(2000)  NULL,
    CoverImageUrl   NVARCHAR(500)   NULL,
    StartDate       DATE            NULL,
    EndDate         DATE            NULL,
    IsPublic        BIT             NOT NULL DEFAULT 0,
    Status          NVARCHAR(20)    NOT NULL DEFAULT 'draft',
    CreatedAt       DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt       DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    
    CONSTRAINT PK_TripPlans         PRIMARY KEY CLUSTERED (TripID),
    CONSTRAINT FK_TripPlans_Owner   FOREIGN KEY (OwnerUserID)
        REFERENCES auth.Users(UserID),
    CONSTRAINT CK_TripPlans_Dates   CHECK (EndDate >= StartDate),
    CONSTRAINT CK_TripPlans_Status  CHECK (
        Status IN ('draft', 'planned', 'ongoing', 'completed', 'canceled')
    )
);

-- Which cities a trip visits
CREATE TABLE trip.TripDestinations (
    TripID    INT   NOT NULL,
    CityID    INT   NOT NULL,
    SortOrder TINYINT NOT NULL DEFAULT 0,
    
    CONSTRAINT PK_TripDestinations PRIMARY KEY CLUSTERED (TripID, CityID),
    CONSTRAINT FK_TripDest_Trip    FOREIGN KEY (TripID)
        REFERENCES trip.TripPlans(TripID) ON DELETE CASCADE,
    CONSTRAINT FK_TripDest_City    FOREIGN KEY (CityID)
        REFERENCES geo.Cities(CityID)
);

CREATE TABLE trip.TripDays (
    DayID       INT             NOT NULL IDENTITY(1,1),
    TripID      INT             NOT NULL,
    DayNumber   TINYINT         NOT NULL, -- Day 1, Day 2, ...
    DayDate     DATE            NULL,
    Title       NVARCHAR(200)   NULL,
    Notes       NVARCHAR(MAX)   NULL,
    
    CONSTRAINT PK_TripDays          PRIMARY KEY CLUSTERED (DayID),
    CONSTRAINT FK_TripDays_Trip     FOREIGN KEY (TripID)
        REFERENCES trip.TripPlans(TripID) ON DELETE CASCADE,
    CONSTRAINT UQ_TripDays_DayNum   UNIQUE (TripID, DayNumber)
);

CREATE TABLE trip.DayItems (
    ItemID          INT             NOT NULL IDENTITY(1,1),
    DayID           INT             NOT NULL,
    ListingID       INT             NOT NULL, -- FK to content.Listings
    SortOrder       TINYINT         NOT NULL DEFAULT 0,
    ArrivalTime     TIME(0)         NULL,
    DepartureTime   TIME(0)         NULL,
    Notes           NVARCHAR(1000)  NULL,
    BookingStatus   NVARCHAR(20)    NOT NULL DEFAULT 'planned',
    BookingRef      NVARCHAR(100)   NULL,
    
    CONSTRAINT PK_DayItems              PRIMARY KEY CLUSTERED (ItemID),
    CONSTRAINT FK_DayItems_Day          FOREIGN KEY (DayID)
        REFERENCES trip.TripDays(DayID) ON DELETE CASCADE,
    CONSTRAINT FK_DayItems_Listing      FOREIGN KEY (ListingID)
        REFERENCES content.Listings(ListingID),
    CONSTRAINT CK_DayItems_BookingStatus CHECK (
        BookingStatus IN ('planned', 'booked', 'completed', 'canceled')
    ),
    CONSTRAINT CK_DayItems_Times CHECK (
        DepartureTime IS NULL OR ArrivalTime IS NULL 
        OR DepartureTime >= ArrivalTime
    )
);

-- Trip collaborators
CREATE TABLE social.TripParticipants (
    TripID      INT             NOT NULL,
    UserID      INT             NOT NULL,
    Role        NVARCHAR(20)    NOT NULL DEFAULT 'viewer',
    -- 'viewer', 'editor', 'co-owner'
    InvitedAt   DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    JoinedAt    DATETIME2(7)    NULL,
    
    CONSTRAINT PK_TripParticipants      PRIMARY KEY CLUSTERED (TripID, UserID),
    CONSTRAINT FK_TripPart_Trip         FOREIGN KEY (TripID)
        REFERENCES trip.TripPlans(TripID) ON DELETE CASCADE,
    CONSTRAINT FK_TripPart_User         FOREIGN KEY (UserID)
        REFERENCES auth.Users(UserID),
    CONSTRAINT CK_TripPart_Role         CHECK (
        Role IN ('viewer', 'editor', 'co-owner')
    )
);
GO
```

---

## Phase 3 — Indexes, Views & Stored Procedures

### 🧠 Concepts You'll Learn
- Clustered vs non-clustered indexes
- Covering indexes & `INCLUDE`
- Indexed views
- Stored procedures with parameters & error handling
- `TRY...CATCH` in T-SQL

---

### Task 3.1 — Indexing Strategy (60 min)

**Concept:** The clustered index IS the table (data is physically ordered by it). Every non-clustered index is a separate structure with pointers back. Over-indexing slows writes; under-indexing kills reads.

```sql
-- Users: frequently searched by email (login) and username
CREATE NONCLUSTERED INDEX IX_Users_Email
    ON auth.Users(Email)
    WHERE DeletedAt IS NULL;  -- filtered index: only active users!

CREATE NONCLUSTERED INDEX IX_Users_Username
    ON auth.Users(Username)
    WHERE DeletedAt IS NULL;

-- Listings: searched by city + type
CREATE NONCLUSTERED INDEX IX_Listings_City_Type
    ON content.Listings(CityID, ListingType)
    INCLUDE (Name, Latitude, Longitude, IsPublished)
    WHERE IsPublished = 1;
-- INCLUDE puts these columns in the leaf level of the index
-- so queries get them without a key lookup (covering index)

-- TripPlans: users look at their own trips
CREATE NONCLUSTERED INDEX IX_TripPlans_Owner
    ON trip.TripPlans(OwnerUserID)
    INCLUDE (Title, StartDate, EndDate, Status, IsPublic);

-- Friendships: fast friend lookup (both directions)
CREATE NONCLUSTERED INDEX IX_Friendships_User2
    ON social.Friendships(UserID2)
    INCLUDE (UserID1, Status);
-- Note: UserID1 is already the leftmost key in the clustered PK
-- This index handles the "reverse" direction lookup
GO
```

> **Filtered Indexes** are a SQL Server (and PostgreSQL) feature not found in MySQL. They index only a subset of rows — `WHERE DeletedAt IS NULL` — making them smaller and faster for active-record queries. This is one of SQL Server's most underused features.

---

### Task 3.2 — Useful Views (45 min)

```sql
-- Full trip overview with day/item counts
CREATE VIEW trip.vw_TripSummary AS
SELECT 
    tp.TripID,
    tp.Title,
    tp.Status,
    tp.StartDate,
    tp.EndDate,
    tp.IsPublic,
    u.Username    AS OwnerUsername,
    u.FirstName   AS OwnerFirstName,
    DATEDIFF(DAY, tp.StartDate, tp.EndDate) + 1 AS DurationDays,
    COUNT(DISTINCT td.DayID)    AS TotalDays,
    COUNT(DISTINCT di.ItemID)   AS TotalItems,
    COUNT(DISTINCT tpart.UserID) AS ParticipantCount
FROM trip.TripPlans tp
JOIN auth.Users u 
    ON u.UserID = tp.OwnerUserID
LEFT JOIN trip.TripDays td 
    ON td.TripID = tp.TripID
LEFT JOIN trip.DayItems di 
    ON di.DayID = td.DayID
LEFT JOIN social.TripParticipants tpart 
    ON tpart.TripID = tp.TripID
WHERE tp.Status <> 'canceled'
  AND u.DeletedAt IS NULL
GROUP BY 
    tp.TripID, tp.Title, tp.Status,
    tp.StartDate, tp.EndDate, tp.IsPublic,
    u.Username, u.FirstName;
GO

-- City listings with full geo context
CREATE VIEW geo.vw_CityDetails AS
SELECT 
    c.CityID,
    c.CityName,
    c.Latitude,
    c.Longitude,
    c.TimeZone,
    p.ProvinceID,
    p.ProvinceName,
    co.CountryID,
    co.CountryName,
    co.CountryCode
FROM geo.Cities c
JOIN geo.Provinces p  ON p.ProvinceID = c.ProvinceID
JOIN geo.Countries co ON co.CountryID = p.CountryID;
GO
```

---

### Task 3.3 — Stored Procedures with Error Handling (60 min)

**Concept:** Stored procedures encapsulate business logic in the database, are compiled (cached execution plans), and support proper `TRY...CATCH` error handling with transactions.

```sql
-- Create a trip and its initial days in one atomic operation
CREATE OR ALTER PROCEDURE trip.usp_CreateTrip
    @OwnerUserID    INT,
    @Title          NVARCHAR(200),
    @Description    NVARCHAR(2000)  = NULL,
    @StartDate      DATE            = NULL,
    @EndDate        DATE            = NULL,
    @IsPublic       BIT             = 0,
    @TripID         INT             OUTPUT  -- return the new TripID
AS
BEGIN
    SET NOCOUNT ON;  -- suppress "X rows affected" messages
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Validate owner exists
        IF NOT EXISTS (
            SELECT 1 FROM auth.Users 
            WHERE UserID = @OwnerUserID AND DeletedAt IS NULL
        )
            THROW 50001, 'User not found or inactive.', 1;
        
        -- Validate dates
        IF @StartDate IS NOT NULL AND @EndDate IS NOT NULL
           AND @EndDate < @StartDate
            THROW 50002, 'EndDate cannot be before StartDate.', 1;
        
        -- Insert the trip
        INSERT INTO trip.TripPlans 
            (OwnerUserID, Title, Description, StartDate, EndDate, IsPublic)
        VALUES 
            (@OwnerUserID, @Title, @Description, @StartDate, @EndDate, @IsPublic);
        
        SET @TripID = SCOPE_IDENTITY();  -- safer than @@IDENTITY
        
        -- Auto-create days if date range provided
        IF @StartDate IS NOT NULL AND @EndDate IS NOT NULL
        BEGIN
            DECLARE @CurrentDate DATE = @StartDate;
            DECLARE @DayNum      TINYINT = 1;
            
            WHILE @CurrentDate <= @EndDate
            BEGIN
                INSERT INTO trip.TripDays (TripID, DayNumber, DayDate)
                VALUES (@TripID, @DayNum, @CurrentDate);
                
                SET @CurrentDate = DATEADD(DAY, 1, @CurrentDate);
                SET @DayNum = @DayNum + 1;
            END;
        END;
        
        COMMIT TRANSACTION;
        
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        
        -- Re-throw with context
        DECLARE @ErrorMsg NVARCHAR(2000) = 
            N'usp_CreateTrip failed: ' + ERROR_MESSAGE();
        THROW 50000, @ErrorMsg, 1;
    END CATCH;
END;
GO

-- Execute it:
DECLARE @NewTripID INT;
EXEC trip.usp_CreateTrip
    @OwnerUserID = 1,
    @Title       = N'Vietnam Adventure 2025',
    @StartDate   = '2025-06-01',
    @EndDate     = '2025-06-07',
    @IsPublic    = 1,
    @TripID      = @NewTripID OUTPUT;

SELECT @NewTripID AS CreatedTripID;
```

> **`SCOPE_IDENTITY()` vs `@@IDENTITY`:** Always use `SCOPE_IDENTITY()`. `@@IDENTITY` returns the last identity inserted in the *session*, including by triggers. `SCOPE_IDENTITY()` is scoped to your current statement — safe even with triggers on the table.

---

## Phase 4 — Transactions, Performance & Query Optimization

### 🧠 Concepts You'll Learn
- ACID properties
- Isolation levels (`READ COMMITTED`, `SNAPSHOT`, `SERIALIZABLE`)
- Reading execution plans
- Statistics and cardinality estimation
- `WITH (NOLOCK)` — when to use and when NOT to

---

### Task 4.1 — Isolation Levels in Practice (45 min)

```sql
-- Enable Read Committed Snapshot Isolation (RCSI)
-- This is the single most impactful change for concurrent read/write workloads.
-- Readers no longer block writers; writers no longer block readers.
ALTER DATABASE TravelPlatform 
    SET READ_COMMITTED_SNAPSHOT ON;
GO

-- Check current isolation level
DBCC USEROPTIONS;

-- Serializable transaction: reserve a booking
-- (No one else can book the same service slot while you're deciding)
BEGIN TRANSACTION;
    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
    
    -- Check availability
    SELECT COUNT(*) AS BookedCount
    FROM trip.DayItems
    WHERE ListingID = 101
      AND BookingStatus = 'booked'
      AND ArrivalTime = '14:00';
    
    -- If available, book it
    UPDATE trip.DayItems
    SET    BookingStatus = 'booked'
    WHERE  ItemID = 55;
    
COMMIT TRANSACTION;
```

> **`WITH (NOLOCK)` warning:** You'll see this everywhere online as a "performance tip." It reads uncommitted data — you can get phantom rows, missing rows, or even duplicate rows. Never use it for financial or booking data. The correct solution is enabling RCSI (above).

---

### Task 4.2 — Query Optimization Patterns (60 min)

```sql
-- BAD: Function on a column prevents index use (non-sargable)
SELECT * FROM auth.Users
WHERE YEAR(CreatedAt) = 2024;

-- GOOD: Range predicate uses index
SELECT * FROM auth.Users
WHERE CreatedAt >= '2024-01-01'
  AND CreatedAt  < '2025-01-01';

-- BAD: Leading wildcard kills index seek
SELECT * FROM auth.Users
WHERE Email LIKE '%@gmail.com';
-- (Phase 5: Full-Text Search solves this properly)

-- GOOD: Trailing wildcard can use index
SELECT * FROM auth.Users
WHERE Username LIKE 'john%';

-- Check your query's execution plan cost
-- Run this in SSMS with "Include Actual Execution Plan" enabled:
SELECT 
    tp.TripID,
    tp.Title,
    COUNT(di.ItemID) AS ItemCount
FROM trip.TripPlans tp
JOIN trip.TripDays td  ON td.TripID = tp.TripID
JOIN trip.DayItems di  ON di.DayID  = td.DayID
WHERE tp.OwnerUserID = 1
  AND tp.Status = 'planned'
GROUP BY tp.TripID, tp.Title;
-- Look for: Index Seeks (good) vs Scans (investigate), Key Lookups (add INCLUDE)
```

---

## Phase 5 — Advanced Features & Production Hardening

### Task 5.1 — Reviews & Ratings System

```sql
CREATE TABLE content.Reviews (
    ReviewID    INT             NOT NULL IDENTITY(1,1),
    ListingID   INT             NOT NULL,
    UserID      INT             NOT NULL,
    TripID      INT             NULL,    -- optional: which trip
    Rating      TINYINT         NOT NULL,
    Title       NVARCHAR(200)   NULL,
    Body        NVARCHAR(MAX)   NULL,
    IsVerified  BIT             NOT NULL DEFAULT 0, -- verified stay/visit
    CreatedAt   DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    
    CONSTRAINT PK_Reviews           PRIMARY KEY CLUSTERED (ReviewID),
    CONSTRAINT FK_Reviews_Listing   FOREIGN KEY (ListingID)
        REFERENCES content.Listings(ListingID),
    CONSTRAINT FK_Reviews_User      FOREIGN KEY (UserID)
        REFERENCES auth.Users(UserID),
    CONSTRAINT CK_Reviews_Rating    CHECK (Rating BETWEEN 1 AND 5),
    -- One review per user per listing
    CONSTRAINT UQ_Reviews_User_Listing UNIQUE (UserID, ListingID)
);

-- Materialized average ratings (update with trigger or scheduled job)
CREATE TABLE content.ListingRatings (
    ListingID       INT             NOT NULL,
    AverageRating   DECIMAL(3,2)    NULL,
    ReviewCount     INT             NOT NULL DEFAULT 0,
    LastCalculated  DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    
    CONSTRAINT PK_ListingRatings    PRIMARY KEY CLUSTERED (ListingID),
    CONSTRAINT FK_ListingRatings    FOREIGN KEY (ListingID)
        REFERENCES content.Listings(ListingID)
);
GO
```

> **Trigger vs Scheduled Job for ratings:** Triggers update ratings on every insert/update — consistent but adds latency to writes. A scheduled job (SQL Server Agent) recalculates every 5 minutes — slightly stale but no write overhead. For a travel platform, **scheduled job wins** — rating precision to the millisecond is never required. ☕ (Triggers are like caffeine — occasionally necessary, often abused.)

---

### Task 5.2 — Full-Text Search

```sql
-- Enable Full-Text Search on the database
-- (Requires Full-Text Search feature installed in SQL Server)
CREATE FULLTEXT CATALOG FT_TravelPlatform AS DEFAULT;

CREATE FULLTEXT INDEX ON content.Listings
    (Name, Description)
    KEY INDEX PK_Listings
    ON FT_TravelPlatform;

CREATE FULLTEXT INDEX ON content.Reviews
    (Title, Body)
    KEY INDEX PK_Reviews
    ON FT_TravelPlatform;
GO

-- Search listings by natural language
SELECT l.ListingID, l.Name, l.ListingType,
       ft.RANK
FROM content.Listings l
INNER JOIN CONTAINSTABLE(
    content.Listings, 
    (Name, Description), 
    '"beach" OR "sunset" OR "ocean view"'
) ft ON ft.[KEY] = l.ListingID
WHERE l.IsPublished = 1
ORDER BY ft.RANK DESC;
```

---

### Task 5.3 — Spatial Geo Queries

```sql
-- Add geography column (Phase 5 enhancement to Cities)
ALTER TABLE geo.Cities
    ADD GeoLocation GEOGRAPHY NULL;

-- Populate from existing lat/long
UPDATE geo.Cities
SET GeoLocation = GEOGRAPHY::Point(Latitude, Longitude, 4326)
WHERE Latitude IS NOT NULL AND Longitude IS NOT NULL;

-- Find all listings within 5km of Ho Chi Minh City center
DECLARE @HCMCenter GEOGRAPHY = GEOGRAPHY::Point(10.7769, 106.7009, 4326);

SELECT 
    l.ListingID,
    l.Name,
    l.ListingType,
    @HCMCenter.STDistance(
        GEOGRAPHY::Point(l.Latitude, l.Longitude, 4326)
    ) / 1000.0 AS DistanceKm
FROM content.Listings l
WHERE l.IsPublished = 1
  AND l.Latitude IS NOT NULL
  AND @HCMCenter.STDistance(
        GEOGRAPHY::Point(l.Latitude, l.Longitude, 4326)
      ) <= 5000  -- meters
ORDER BY DistanceKm;
```

---

### Task 5.4 — Audit Log Table

```sql
CREATE TABLE dbo.AuditLog (
    AuditID     BIGINT          NOT NULL IDENTITY(1,1),
    TableName   NVARCHAR(100)   NOT NULL,
    RecordID    INT             NOT NULL,
    Action      CHAR(1)         NOT NULL,  -- 'I'nsert, 'U'pdate, 'D'elete
    ChangedBy   INT             NULL,       -- UserID
    ChangedAt   DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    OldValues   NVARCHAR(MAX)   NULL,       -- JSON snapshot
    NewValues   NVARCHAR(MAX)   NULL,       -- JSON snapshot
    
    CONSTRAINT PK_AuditLog PRIMARY KEY CLUSTERED (AuditID)
);
-- Note: Partition this table by month in production (billions of rows fast)
GO
```

---

## 📊 Complete Schema Overview

```
auth          geo              content             trip                social
─────────     ───────────      ───────────────     ────────────────    ──────────────────
Users         Countries        Listings            TripPlans           Friendships
UserProfiles  Provinces        ├── Places          TripDestinations    TripParticipants
              Cities           ├── Activities      TripDays
                               └── Services        DayItems
                               Reviews
                               ListingRatings
```

---

## 🗓️ Your Daily Practice Plan

| Day | Task |
|-----|------|
| 1 | Create DB, schemas, `auth.Users` with all constraints |
| 2 | Add geo hierarchy, seed with real country/city data |
| 3 | Build friendships, write friend-query |
| 4 | Build content listings + places/services |
| 5 | Build full trip structure (plans → days → items) |
| 6 | Add all indexes, compare execution plans before/after |
| 7 | Write 3 stored procedures with `TRY...CATCH` |
| 8 | Reviews system + materialized ratings |
| 9 | Full-text search + spatial queries |
| 10 | Audit log + soft delete patterns everywhere |

---

## 💡 Key SQL Server Differences to Remember

| Feature | SQL Server | PostgreSQL | MySQL |
|---------|-----------|------------|-------|
| Boolean | `BIT` | `BOOLEAN` | `TINYINT(1)` |
| Unicode string | `NVARCHAR` | `VARCHAR` (UTF-8) | `VARCHAR` + charset |
| Auto-increment | `IDENTITY(1,1)` | `SERIAL` / `GENERATED ALWAYS` | `AUTO_INCREMENT` |
| Current UTC time | `SYSUTCDATETIME()` | `NOW() AT TIME ZONE 'UTC'` | `UTC_TIMESTAMP()` |
| Filtered index | ✅ Supported | ✅ Partial index | ❌ Not supported |
| Full-text search | Built-in `CONTAINSTABLE` | `tsvector` / `tsquery` | Built-in but weaker |
| Spatial | `GEOGRAPHY` type | PostGIS extension | Geometry type |
| Try/Catch | `TRY...CATCH` + `THROW` | `BEGIN...EXCEPTION` | Limited |
| Execution plan | SSMS visual plan | `EXPLAIN ANALYZE` | `EXPLAIN` |

---
