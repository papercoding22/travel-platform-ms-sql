# Task 1.2 — Designing the `auth.Users` Table

Before writing any SQL, let's understand **every decision** we're about to make.

---

## 🧠 Concept 1 — The Anatomy of a Well-Designed Table

Every column you define answers three questions:

```
1. What is this data?          → data type
2. Can it be missing?          → NULL vs NOT NULL
3. What rules must it obey?    → constraints & defaults
```

Skipping any of these on day one means fixing broken data in production later. That's always painful.

---

## 🧠 Concept 2 — Choosing the Right Data Types

These are the SQL Server types we'll use in `auth.Users` and why:

| Type                | Used For                             | Why NOT something else                                                                  |
| ------------------- | ------------------------------------ | --------------------------------------------------------------------------------------- |
| `INT IDENTITY(1,1)` | Primary key                          | Simple, fast, 4 bytes. GUIDs are 16 bytes and fragment indexes                          |
| `NVARCHAR(n)`       | Names, emails, usernames             | `N` prefix = Unicode → stores Vietnamese, Arabic, Chinese. `VARCHAR` would corrupt them |
| `BIT`               | Boolean flags (IsActive, IsVerified) | SQL Server has no `BOOLEAN`. `BIT` is the correct equivalent                            |
| `DATETIME2(7)`      | Timestamps                           | More precise than `DATETIME`, smaller than `DATETIMEOFFSET`. Use UTC always             |

> **Why `NVARCHAR` matters for your platform:** A user named `Nguyễn Văn Anh` stored in `VARCHAR` gets corrupted to `Nguy?n V?n Anh`. On a travel platform with international users, this is a critical choice, not an optional one.

---

## 🧠 Concept 3 — Types of Constraints

| Constraint    | Purpose                        | Example                                        |
| ------------- | ------------------------------ | ---------------------------------------------- |
| `PRIMARY KEY` | Uniquely identifies each row   | `UserID`                                       |
| `UNIQUE`      | No two rows share this value   | `Email`, `Username`                            |
| `NOT NULL`    | Value is mandatory             | `Email`, `PasswordHash`                        |
| `DEFAULT`     | Value used when not supplied   | `IsActive = 1`, `CreatedAt = SYSUTCDATETIME()` |
| `CHECK`       | Value must satisfy a condition | Email format, username length                  |

Think of constraints as **database-level unit tests** — they run on every insert and update, forever, without you remembering to call them.

---

## The Full Script — Block by Block

Open SSMS, make sure your context is `TravelPlatform` (check the dropdown at the top of the editor), then write each block.

---

### Block 1 — Create the Table

```sql
USE TravelPlatform;
GO

CREATE TABLE auth.Users (

    -- =========================================================
    -- PRIMARY KEY
    -- IDENTITY(1,1) = start at 1, increment by 1
    -- SQL Server manages this automatically — you never insert UserID
    -- =========================================================
    UserID        INT             NOT NULL IDENTITY(1,1),

    -- =========================================================
    -- CORE IDENTITY COLUMNS
    -- NVARCHAR = Unicode string (N = National Character Set)
    -- The number is the MAX character count, not bytes
    -- NVARCHAR(50) can hold 50 chars whether they're A or Ă or 安
    -- =========================================================
    Username      NVARCHAR(50)    NOT NULL,
    Email         NVARCHAR(255)   NOT NULL,

    -- Never store plaintext passwords — store a hash (bcrypt, Argon2, etc.)
    -- Your app layer handles hashing; the DB just stores the result
    PasswordHash  NVARCHAR(255)   NOT NULL,

    -- =========================================================
    -- PROFILE COLUMNS — nullable because users fill these later
    -- =========================================================
    FirstName     NVARCHAR(100)   NULL,
    LastName      NVARCHAR(100)   NULL,
    Bio           NVARCHAR(1000)  NULL,
    AvatarUrl     NVARCHAR(500)   NULL,

    -- =========================================================
    -- STATUS FLAGS
    -- BIT = 0 or 1 (SQL Server's boolean)
    -- DEFAULT runs when the column is not included in INSERT
    -- IsActive = 1  → account is usable
    -- IsVerified = 0 → email not yet confirmed
    -- =========================================================
    IsActive      BIT             NOT NULL DEFAULT 1,
    IsVerified    BIT             NOT NULL DEFAULT 0,

    -- =========================================================
    -- TIMESTAMPS
    -- DATETIME2(7) = date + time with 7 decimal places (100ns precision)
    -- SYSUTCDATETIME() = current UTC time from the server
    -- Always store UTC — convert to local time in the application layer
    -- LastLoginAt is NULL until the user logs in for the first time
    -- =========================================================
    CreatedAt     DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    UpdatedAt     DATETIME2(7)    NOT NULL DEFAULT SYSUTCDATETIME(),
    LastLoginAt   DATETIME2(7)    NULL,

    -- =========================================================
    -- SOFT DELETE
    -- NULL = user is alive
    -- A timestamp = when the user was "deleted"
    -- We never hard-delete users — trip history, reviews must stay intact
    -- =========================================================
    DeletedAt     DATETIME2(7)    NULL,

    -- =========================================================
    -- CONSTRAINTS (named explicitly — critical for maintainability)
    -- Anonymous constraints get names like PK__Users__1234ABCD
    -- which tells you nothing when an error references them
    -- =========================================================

    -- Clustered PK = the table is physically sorted by UserID on disk
    CONSTRAINT PK_Users          PRIMARY KEY CLUSTERED (UserID),

    -- No two users share an email or username
    CONSTRAINT UQ_Users_Email    UNIQUE (Email),
    CONSTRAINT UQ_Users_Username UNIQUE (Username),

    -- Basic email shape validation
    -- Not a full RFC 5321 check — that belongs in your app layer
    -- But catches obvious garbage like 'notanemail' or '@nodomain'
    CONSTRAINT CK_Users_Email    CHECK (Email LIKE '%_@_%._%'),

    -- Username rules: minimum 3 chars, no spaces
    CONSTRAINT CK_Users_Username CHECK (
        LEN(Username) >= 3
        AND Username NOT LIKE '% %'
    )
);
GO
```

---

### Block 2 — Verify the Table Structure

```sql
-- Inspect every column: type, length, nullability, default
SELECT
    COLUMN_NAME,
    DATA_TYPE,
    CHARACTER_MAXIMUM_LENGTH    AS MaxLength,
    IS_NULLABLE,
    COLUMN_DEFAULT
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'auth'
  AND TABLE_NAME   = 'Users'
ORDER BY ORDINAL_POSITION;
```

**Expected output:**

```
COLUMN_NAME    DATA_TYPE    MaxLength  IS_NULLABLE  COLUMN_DEFAULT
-----------    ---------    ---------  -----------  --------------
UserID         int          NULL       NO           NULL
Username       nvarchar     50         NO           NULL
Email          nvarchar     255        NO           NULL
PasswordHash   nvarchar     255        NO           NULL
FirstName      nvarchar     100        YES          NULL
LastName       nvarchar     100        YES          NULL
Bio            nvarchar     1000       YES          NULL
AvatarUrl      nvarchar     500        YES          NULL
IsActive       bit          NULL       NO           ((1))
IsVerified     bit          NULL       NO           ((0))
CreatedAt      datetime2    NULL       NO           (sysutcdatetime())
UpdatedAt      datetime2    NULL       NO           (sysutcdatetime())
LastLoginAt    datetime2    NULL       YES          NULL
DeletedAt      datetime2    NULL       YES          NULL
```

---

### Block 3 — Verify the Constraints

```sql
-- See all constraints on auth.Users
SELECT
    c.CONSTRAINT_NAME,
    c.CONSTRAINT_TYPE,
    cc.CHECK_CLAUSE
FROM INFORMATION_SCHEMA.TABLE_CONSTRAINTS c
LEFT JOIN INFORMATION_SCHEMA.CHECK_CONSTRAINTS cc
    ON cc.CONSTRAINT_NAME = c.CONSTRAINT_NAME
WHERE c.TABLE_SCHEMA = 'auth'
  AND c.TABLE_NAME   = 'Users'
ORDER BY c.CONSTRAINT_TYPE;
```

**Expected output:**

```
CONSTRAINT_NAME       CONSTRAINT_TYPE  CHECK_CLAUSE
-------------------   ---------------  ------------------------------------------
CK_Users_Email        CHECK            ([Email] like '%_@_%._%')
CK_Users_Username     CHECK            ([Username] like '% %')... len >= 3
PK_Users              PRIMARY KEY      NULL
UQ_Users_Email        UNIQUE           NULL
UQ_Users_Username     UNIQUE           NULL
```

---

### Block 4 — Test It With Real Data

```sql
-- ✅ This should SUCCEED
INSERT INTO auth.Users (Username, Email, PasswordHash, FirstName, LastName)
VALUES ('trung_dev', 'trung@example.com', 'hashed_password_here', N'Trung', N'Nguyen');

-- ✅ Check what was inserted — notice UserID and timestamps auto-populated
SELECT
    UserID,
    Username,
    Email,
    FirstName,
    IsActive,
    IsVerified,
    CreatedAt,
    DeletedAt
FROM auth.Users;
```

Notice what you **did not have to provide**:

- `UserID` — auto-assigned by `IDENTITY`
- `IsActive` — defaulted to `1`
- `IsVerified` — defaulted to `0`
- `CreatedAt` / `UpdatedAt` — defaulted to current UTC time
- `DeletedAt` — defaulted to `NULL`

---

### Block 5 — Test the Constraints (Make Them Break)

Run each of these **one at a time**. Each one should fail with an error:

```sql
-- ❌ FAIL: duplicate email
INSERT INTO auth.Users (Username, Email, PasswordHash)
VALUES ('another_user', 'trung@example.com', 'hash');
-- Error: Violation of UNIQUE constraint 'UQ_Users_Email'

-- ❌ FAIL: invalid email format
INSERT INTO auth.Users (Username, Email, PasswordHash)
VALUES ('test_user', 'not-an-email', 'hash');
-- Error: The INSERT statement conflicted with the CHECK constraint 'CK_Users_Email'

-- ❌ FAIL: username too short
INSERT INTO auth.Users (Username, Email, PasswordHash)
VALUES ('ab', 'ab@example.com', 'hash');
-- Error: The INSERT statement conflicted with the CHECK constraint 'CK_Users_Username'

-- ❌ FAIL: username has a space
INSERT INTO auth.Users (Username, Email, PasswordHash)
VALUES ('bad user', 'bad@example.com', 'hash');
-- Error: The INSERT statement conflicted with the CHECK constraint 'CK_Users_Username'

-- ❌ FAIL: missing required field (Email is NOT NULL)
INSERT INTO auth.Users (Username, PasswordHash)
VALUES ('no_email_user', 'hash');
-- Error: Cannot insert the value NULL into column 'Email'
```

Each error message tells you **exactly which constraint fired**. This is why we name constraints explicitly.

---

## 📊 Design Decisions Summary

| Decision         | Choice                                  | Alternative              | Why we chose this                                                   |
| ---------------- | --------------------------------------- | ------------------------ | ------------------------------------------------------------------- |
| Primary key      | `INT IDENTITY`                          | `UNIQUEIDENTIFIER`       | Smaller, faster, sequential. GUIDs fragment clustered indexes       |
| String type      | `NVARCHAR`                              | `VARCHAR`                | Unicode support — essential for international names                 |
| Timestamps       | `DATETIME2(7)`                          | `DATETIME`               | Higher precision, smaller storage, no Y2K-era baggage               |
| Time zone        | UTC via `SYSUTCDATETIME()`              | `DATETIMEOFFSET`         | Store UTC, convert in app. Simpler and consistent                   |
| Soft delete      | `DeletedAt DATETIME2 NULL`              | Hard `DELETE`            | Preserves trip history, reviews, audit trail                        |
| Constraint names | Explicit (`PK_Users`, `CK_Users_Email`) | Let SQL Server auto-name | Auto-names like `PK__Users__CB9A1CFF` are useless in error messages |

---

## 🔍 What to Confirm in Object Explorer

```
TravelPlatform
└── Tables
    └── auth.Users          ← right-click → Design to see columns visually
        └── Columns
            ├── UserID (PK, int, not null)
            ├── Username (nvarchar(50), not null)
            ├── Email (nvarchar(255), not null)
            └── ...
        └── Constraints
            ├── PK_Users
            ├── UQ_Users_Email
            ├── UQ_Users_Username
            ├── CK_Users_Email
            └── CK_Users_Username
```

Right-click `auth.Users` → **Select Top 1000 Rows** to see your inserted test data in a grid view.

---

Run all 5 blocks, confirm the constraint errors fire correctly, and let me know what you see. Then we move to **Task 1.3 — the Soft Delete pattern and the `ActiveUsers` view**. 🚀
