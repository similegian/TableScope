/* What another session does while the tests run */

DO TRANSACTION:
    CREATE customer.
    customer.name = "other session".
END.

QUIT.
