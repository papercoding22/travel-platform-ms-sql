-- ❌ FAIL: duplicate email
INSERT INTO
	auth.Users (Username, Email, PasswordHash)
VALUES
	('another_user', 'trung@example.com', 'hash');

-- Error: Violation of UNIQUE constraint 'UQ_Users_Email'
-- ❌ FAIL: invalid email format
INSERT INTO
	auth.Users (Username, Email, PasswordHash)
VALUES
	('test_user', 'not-an-email', 'hash');

-- Error: The INSERT statement conflicted with the CHECK constraint 'CK_Users_Email'
-- ❌ FAIL: username too short
INSERT INTO
	auth.Users (Username, Email, PasswordHash)
VALUES
	('ab', 'ab@example.com', 'hash');

-- Error: The INSERT statement conflicted with the CHECK constraint 'CK_Users_Username'
-- ❌ FAIL: username has a space
INSERT INTO
	auth.Users (Username, Email, PasswordHash)
VALUES
	('bad user', 'bad@example.com', 'hash');

-- Error: The INSERT statement conflicted with the CHECK constraint 'CK_Users_Username'
-- ❌ FAIL: missing required field (Email is NOT NULL)
INSERT INTO
	auth.Users (Username, PasswordHash)
VALUES
	('no_email_user', 'hash');

-- Error: Cannot insert the value NULL into column 'Email'