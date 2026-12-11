      ******************************************************************
      * Working storage for the shared account/card ownership check.
      * Procedure division copybook: CSOWNPDY (9900-CHECK-OWNERSHIP).
      *
      * Caller sets OWN-CHK-ACCT-ID-X and/or OWN-CHK-CARD-NUM (unused
      * key = SPACES), PERFORMs 9900-CHECK-OWNERSHIP THRU
      * 9900-CHECK-OWNERSHIP-EXIT and tests OWN-ACCESS-GRANTED.
      *
      * The signed-on user is bound to a customer through USRSEC: the
      * first 9 bytes of SEC-USR-FILLER (CSUSR01Y, offset 57) hold the
      * customer id. A blank/non-numeric or zero id owns nothing.
      ******************************************************************
       01  OWN-CHECK-AREA.
           05  OWN-CHK-ACCT-ID-X             PIC X(11) VALUE SPACES.
           05  OWN-CHK-ACCT-ID REDEFINES OWN-CHK-ACCT-ID-X
                                             PIC 9(11).
           05  OWN-CHK-CARD-NUM              PIC X(16) VALUE SPACES.
           05  OWN-CHK-RESULT                PIC X(01) VALUE 'N'.
               88  OWN-ACCESS-GRANTED                  VALUE 'Y'.
               88  OWN-ACCESS-DENIED                   VALUE 'N'.
           05  OWN-CHK-RESP                  PIC S9(08) BINARY.
           05  OWN-CHK-CACHED-USR-ID         PIC X(08) VALUE SPACES.
           05  OWN-CHK-USR-TYPE              PIC X(01) VALUE SPACES.
           05  OWN-CHK-USR-CUST-ID           PIC 9(09) VALUE ZEROES.
           05  OWN-LIT-USRSEC-FILE           PIC X(08) VALUE 'USRSEC  '.
           05  OWN-LIT-XREF-FILE             PIC X(08) VALUE 'CCXREF  '.
           05  OWN-LIT-XREF-ACCT-PATH        PIC X(08) VALUE 'CXACAIX '.
           05  OWN-LIT-DENIED-MSG            PIC X(50) VALUE
               'Not authorized to access this account or card'.
      *    USRSEC record (CSUSR01Y layout, 80 bytes)
       01  OWN-USR-REC.
           05  OWN-USR-ID                    PIC X(08).
           05  FILLER                        PIC X(48).
           05  OWN-USR-TYPE                  PIC X(01).
           05  OWN-USR-CUST-ID-X             PIC X(09).
           05  OWN-USR-CUST-ID REDEFINES OWN-USR-CUST-ID-X
                                             PIC 9(09).
           05  FILLER                        PIC X(14).
      *    Card cross-reference record (CVACT03Y layout, 50 bytes)
       01  OWN-XREF-REC.
           05  OWN-XREF-CARD-NUM             PIC X(16).
           05  OWN-XREF-CUST-ID              PIC 9(09).
           05  OWN-XREF-ACCT-ID              PIC 9(11).
           05  FILLER                        PIC X(14).
