-- ✅ This should SUCCEED
INSERT INTO
	auth.Users (
		Username,
		Email,
		PasswordHash,
		FirstName,
		LastName
	)
VALUES
	(
		'trung_dev',
		'trung@example.com',
		'hashed_password_here',
		N'Trung',
		N'Nguyen'
	);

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
FROM
	auth.Users;