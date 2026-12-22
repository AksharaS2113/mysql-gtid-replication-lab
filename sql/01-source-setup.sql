-- Run on db1 (source). Replace CHANGE_ME with your own password.
CREATE USER 'repl'@'192.168.122.%' IDENTIFIED BY 'CHANGE_ME';
GRANT REPLICATION SLAVE ON *.* TO 'repl'@'192.168.122.%';

CREATE DATABASE labdb;
CREATE TABLE labdb.t (
  id      INT PRIMARY KEY,
  note    VARCHAR(50),
  created TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO labdb.t (id, note) VALUES (1,'first'), (2,'second');

SELECT @@server_uuid, @@gtid_executed;
