USE TravelPlatform;

GO
CREATE TABLE
	auth.Users (
		-- =========================================================
		-- PRIMARY KEY
		-- IDENTITY(1,1) = start at 1, increment by 1
		-- SQL Server manages this automatically — you never insert UserID
		-- =========================================================
		UserID INT NOT NULL IDENTITY (1, 1),
		-- =========================================================
		-- CORE IDENTITY COLUMNS
		-- NVARCHAR = Unicode string (N = National Character Set)
		-- The number is the MAX character count, not bytes
		-- NVARCHAR(50) can hold 50 chars whether they're A or Ă or 安
		-- =========================================================
		Username NVARCHAR (50) NOT NULL,
		Email NVARCHAR (255) NOT NULL,
		-- Never store plaintext passwords — store a hash (bcrypt, Argon2, etc.)
		-- Your app layer handles hashing; the DB just stores the result
		PasswordHash NVARCHAR (255) NOT NULL,
		-- =========================================================
		-- PROFILE COLUMNS — nullable because users fill these later
		-- =========================================================
		FirstName NVARCHAR (100) NULL,
		LastName NVARCHAR (100) NULL,
		Bio NVARCHAR (1000) NULL,
		AvatarUrl NVARCHAR (500) NULL,
		-- =========================================================
		-- STATUS FLAGS
		-- BIT = 0 or 1 (SQL Server's boolean)
		-- DEFAULT runs when the column is not included in INSERT
		-- IsActive = 1  → account is usable
		-- IsVerified = 0 → email not yet confirmed
		-- =========================================================
		IsActive BIT NOT NULL DEFAULT 1,
		IsVerified BIT NOT NULL DEFAULT 0,
		-- =========================================================
		-- TIMESTAMPS
		-- DATETIME2(7) = date + time with 7 decimal places (100ns precision)
		-- SYSUTCDATETIME() = current UTC time from the server
		-- Always store UTC — convert to local time in the application layer
		-- LastLoginAt is NULL until the user logs in for the first time
		-- =========================================================
		CreatedAt DATETIME2 (7) NOT NULL DEFAULT SYSUTCDATETIME (),
		UpdatedAt DATETIME2 (7) NOT NULL DEFAULT SYSUTCDATETIME (),
		LastLoginAt DATETIME2 (7) NULL,
		-- =========================================================
		-- SOFT DELETE
		-- NULL = user is alive
		-- A timestamp = when the user was "deleted"
		-- We never hard-delete users — trip history, reviews must stay intact
		-- =========================================================
		DeletedAt DATETIME2 (7) NULL,
		-- =========================================================
		-- CONSTRAINTS (named explicitly — critical for maintainability)
		-- Anonymous constraints get names like PK__Users__1234ABCD
		-- which tells you nothing when an error references them
		-- =========================================================
		-- Clustered PK = the table is physically sorted by UserID on disk
		CONSTRAINT PK_Users PRIMARY KEY CLUSTERED (UserID),
		-- No two users share an email or username
		CONSTRAINT UQ_Users_Email UNIQUE (Email),
		CONSTRAINT UQ_Users_Username UNIQUE (Username),
		-- Basic email shape validation
		-- Not a full RFC 5321 check — that belongs in your app layer
		-- But catches obvious garbage like 'notanemail' or '@nodomain'
		CONSTRAINT CK_Users_Email CHECK (Email LIKE '%_@_%._%'),
		-- Username rules: minimum 3 chars, no spaces
		CONSTRAINT CK_Users_Username CHECK (
			LEN (Username) >= 3
			AND Username NOT LIKE '% %'
		)
	);

GO