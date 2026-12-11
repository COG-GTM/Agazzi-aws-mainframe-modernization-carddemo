      * Test stub for EXEC CICS READ in the OWNCHK harness: serves
      * USRSEC (key 8), CCXREF (key card 16) and CXACAIX (alternate
      * key acct 11, first match) from USRSEC.dat / CARDXREF.dat.
      * RESP 0 = NORMAL, 13 = NOTFND.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. CICSREAD.
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT USRFILE ASSIGN TO 'USRSEC.dat'
               ORGANIZATION IS LINE SEQUENTIAL.
           SELECT XREFFILE ASSIGN TO 'CARDXREF.dat'
               ORGANIZATION IS LINE SEQUENTIAL.
       DATA DIVISION.
       FILE SECTION.
       FD USRFILE.
       01 USR-LINE                     PIC X(80).
       FD XREFFILE.
       01 XREF-LINE                    PIC X(50).
       WORKING-STORAGE SECTION.
       01 WS-LOADED                    PIC X VALUE 'N'.
       01 WS-EOF                       PIC X.
       01 WS-I                         PIC 9(4) COMP.
       01 WS-USR-CNT                   PIC 9(4) COMP VALUE 0.
       01 WS-USR-TAB.
          05 WS-USR OCCURS 100         PIC X(80).
       01 WS-XREF-CNT                  PIC 9(4) COMP VALUE 0.
       01 WS-XREF-TAB.
          05 WS-XREF OCCURS 500        PIC X(50).
       LINKAGE SECTION.
       01 LK-DATASET                   PIC X(08).
       01 LK-RIDFLD                    PIC X(16).
       01 LK-INTO                      PIC X(80).
       01 LK-RESP                      PIC S9(08) BINARY.
       PROCEDURE DIVISION USING LK-DATASET LK-RIDFLD LK-INTO LK-RESP.
       MAIN-PARA.
           IF WS-LOADED = 'N'
              PERFORM LOAD-FILES
           END-IF
           MOVE 13 TO LK-RESP
           EVALUATE LK-DATASET
              WHEN 'USRSEC  '
                 PERFORM VARYING WS-I FROM 1 BY 1
                         UNTIL WS-I > WS-USR-CNT
                    IF WS-USR(WS-I)(1:8) = LK-RIDFLD(1:8)
                       MOVE WS-USR(WS-I) TO LK-INTO(1:80)
                       MOVE 0 TO LK-RESP
                       EXIT PERFORM
                    END-IF
                 END-PERFORM
              WHEN 'CCXREF  '
                 PERFORM VARYING WS-I FROM 1 BY 1
                         UNTIL WS-I > WS-XREF-CNT
                    IF WS-XREF(WS-I)(1:16) = LK-RIDFLD(1:16)
                       MOVE WS-XREF(WS-I) TO LK-INTO(1:50)
                       MOVE 0 TO LK-RESP
                       EXIT PERFORM
                    END-IF
                 END-PERFORM
              WHEN 'CXACAIX '
                 PERFORM VARYING WS-I FROM 1 BY 1
                         UNTIL WS-I > WS-XREF-CNT
                    IF WS-XREF(WS-I)(26:11) = LK-RIDFLD(1:11)
                       MOVE WS-XREF(WS-I) TO LK-INTO(1:50)
                       MOVE 0 TO LK-RESP
                       EXIT PERFORM
                    END-IF
                 END-PERFORM
           END-EVALUATE
           GOBACK.
       LOAD-FILES.
           MOVE 'Y' TO WS-LOADED
           OPEN INPUT USRFILE
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL WS-EOF = 'Y'
              READ USRFILE
                 AT END MOVE 'Y' TO WS-EOF
                 NOT AT END
                    ADD 1 TO WS-USR-CNT
                    MOVE USR-LINE TO WS-USR(WS-USR-CNT)
              END-READ
           END-PERFORM
           CLOSE USRFILE
           OPEN INPUT XREFFILE
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL WS-EOF = 'Y'
              READ XREFFILE
                 AT END MOVE 'Y' TO WS-EOF
                 NOT AT END
                    ADD 1 TO WS-XREF-CNT
                    MOVE XREF-LINE TO WS-XREF(WS-XREF-CNT)
              END-READ
           END-PERFORM
           CLOSE XREFFILE.
