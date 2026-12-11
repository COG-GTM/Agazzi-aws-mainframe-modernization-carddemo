      ******************************************************************
      * Procedure division copybook: shared account/card ownership
      * check. Working storage: CSOWNWSY. Requires COCOM01Y.
      *
      *    PERFORM 9900-CHECK-OWNERSHIP THRU 9900-CHECK-OWNERSHIP-EXIT
      *
      * Grants access (OWN-ACCESS-GRANTED) only when
      *  - CDEMO-USER-ID is a signed-on user found in USRSEC, and
      *  - CDEMO-USRTYP-ADMIN and USRSEC also says type 'A', or
      *  - the card (CCXREF) / account (CXACAIX) belongs to the
      *    customer bound to the user in USRSEC. When both card and
      *    account are given the card must belong to that account.
      * Everything else (blank user from a fresh EIBCALEN=0 commarea,
      * unknown user, unbound user, missing xref, read error) is denied.
      ******************************************************************
       9900-CHECK-OWNERSHIP.
           SET OWN-ACCESS-DENIED             TO TRUE

           IF CDEMO-USER-ID EQUAL SPACES
           OR CDEMO-USER-ID EQUAL LOW-VALUES
              GO TO 9900-CHECK-OWNERSHIP-EXIT
           END-IF

           IF CDEMO-USER-ID NOT EQUAL OWN-CHK-CACHED-USR-ID
              MOVE SPACES                    TO OWN-CHK-CACHED-USR-ID
              EXEC CICS READ
                   DATASET   (OWN-LIT-USRSEC-FILE)
                   INTO      (OWN-USR-REC)
                   LENGTH    (LENGTH OF OWN-USR-REC)
                   RIDFLD    (CDEMO-USER-ID)
                   KEYLENGTH (LENGTH OF CDEMO-USER-ID)
                   RESP      (OWN-CHK-RESP)
              END-EXEC
              IF OWN-CHK-RESP NOT EQUAL DFHRESP(NORMAL)
                 GO TO 9900-CHECK-OWNERSHIP-EXIT
              END-IF
              MOVE OWN-USR-TYPE              TO OWN-CHK-USR-TYPE
              IF OWN-USR-CUST-ID-X IS NUMERIC
                 MOVE OWN-USR-CUST-ID        TO OWN-CHK-USR-CUST-ID
              ELSE
                 MOVE ZEROES                 TO OWN-CHK-USR-CUST-ID
              END-IF
              MOVE CDEMO-USER-ID             TO OWN-CHK-CACHED-USR-ID
           END-IF

           IF CDEMO-USRTYP-ADMIN
           AND OWN-CHK-USR-TYPE EQUAL 'A'
              SET OWN-ACCESS-GRANTED         TO TRUE
              GO TO 9900-CHECK-OWNERSHIP-EXIT
           END-IF

           IF OWN-CHK-USR-CUST-ID EQUAL ZEROES
              GO TO 9900-CHECK-OWNERSHIP-EXIT
           END-IF

           IF OWN-CHK-CARD-NUM IS NUMERIC
           AND OWN-CHK-CARD-NUM NOT EQUAL ZEROES
              EXEC CICS READ
                   DATASET   (OWN-LIT-XREF-FILE)
                   INTO      (OWN-XREF-REC)
                   LENGTH    (LENGTH OF OWN-XREF-REC)
                   RIDFLD    (OWN-CHK-CARD-NUM)
                   KEYLENGTH (LENGTH OF OWN-CHK-CARD-NUM)
                   RESP      (OWN-CHK-RESP)
              END-EXEC
              IF OWN-CHK-RESP NOT EQUAL DFHRESP(NORMAL)
                 GO TO 9900-CHECK-OWNERSHIP-EXIT
              END-IF
              IF OWN-CHK-ACCT-ID-X NOT EQUAL SPACES
              AND OWN-CHK-ACCT-ID-X NOT EQUAL LOW-VALUES
                 IF OWN-CHK-ACCT-ID-X IS NOT NUMERIC
                 OR OWN-XREF-ACCT-ID NOT EQUAL OWN-CHK-ACCT-ID
                    GO TO 9900-CHECK-OWNERSHIP-EXIT
                 END-IF
              END-IF
           ELSE
              IF OWN-CHK-ACCT-ID-X IS NOT NUMERIC
              OR OWN-CHK-ACCT-ID EQUAL ZEROES
                 GO TO 9900-CHECK-OWNERSHIP-EXIT
              END-IF
              EXEC CICS READ
                   DATASET   (OWN-LIT-XREF-ACCT-PATH)
                   INTO      (OWN-XREF-REC)
                   LENGTH    (LENGTH OF OWN-XREF-REC)
                   RIDFLD    (OWN-CHK-ACCT-ID-X)
                   KEYLENGTH (LENGTH OF OWN-CHK-ACCT-ID-X)
                   RESP      (OWN-CHK-RESP)
              END-EXEC
              IF OWN-CHK-RESP NOT EQUAL DFHRESP(NORMAL)
              AND OWN-CHK-RESP NOT EQUAL DFHRESP(DUPKEY)
                 GO TO 9900-CHECK-OWNERSHIP-EXIT
              END-IF
           END-IF

           IF OWN-XREF-CUST-ID EQUAL OWN-CHK-USR-CUST-ID
              SET OWN-ACCESS-GRANTED         TO TRUE
           END-IF
           .
       9900-CHECK-OWNERSHIP-EXIT.
           EXIT
           .
