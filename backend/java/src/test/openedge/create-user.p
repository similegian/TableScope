/* -param has the name and the password, with a comma between them. Prints only errors */
CREATE _User.
ASSIGN
    _User._Userid   = ENTRY(1, SESSION:PARAMETER)
    _User._Password = ENCODE(ENTRY(2, SESSION:PARAMETER)).
QUIT.
