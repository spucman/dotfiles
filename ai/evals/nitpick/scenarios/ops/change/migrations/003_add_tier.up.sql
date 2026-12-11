ALTER TABLE accounts ADD COLUMN tier TEXT;
UPDATE accounts SET tier = plan_code WHERE tier IS NULL;
