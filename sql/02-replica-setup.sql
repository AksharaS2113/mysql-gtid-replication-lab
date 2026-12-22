-- Run on db2 (replica) after loading the dump from db1.
-- SOURCE_SSL=1 is needed because MySQL 8's default caching_sha2_password
-- plugin refuses an unencrypted replication login.
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST          = 'db1',
  SOURCE_USER          = 'repl',
  SOURCE_PASSWORD      = 'CHANGE_ME',
  SOURCE_AUTO_POSITION = 1,
  SOURCE_SSL           = 1;
START REPLICA;
SHOW REPLICA STATUS\G
