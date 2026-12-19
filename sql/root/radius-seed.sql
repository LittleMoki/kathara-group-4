-- Group 4 NAC identities (managed afterwards in daloRADIUS)
INSERT INTO radcheck (username, attribute, op, value) VALUES
 ('alice',   'Cleartext-Password', ':=', 'Alice#2026'),
 ('sectest', 'Cleartext-Password', ':=', 'SecTest#2026'),
 ('bob',     'Cleartext-Password', ':=', 'Bob#2026'),
 ('bob',     'Auth-Type',          ':=', 'Reject');
INSERT INTO radusergroup (username, groupname, priority) VALUES
 ('alice','office-users',1), ('sectest','security-team',1), ('bob','disabled',1);
INSERT INTO nas (nasname, shortname, type, ports, secret, description) VALUES
 ('10.4.99.11','office-ovs','other',2,'G4-NAC-Secret','Office OVS - 802.1X authenticator');
INSERT INTO userinfo (username, firstname, lastname, email, department, company, creationdate, creationby) VALUES
 ('alice','Alice','Office','alice@g4.lab','Office','Group 4 Manufacturing',NOW(),'seed'),
 ('sectest','Security','Tester','sec@g4.lab','Security','Group 4 Manufacturing',NOW(),'seed'),
 ('bob','Bob','Disabled','bob@g4.lab','Office','Group 4 Manufacturing',NOW(),'seed');
