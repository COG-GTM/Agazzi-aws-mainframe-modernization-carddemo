      * OWNCHK harness: runs the shared ownership check paragraph
      * (app/cpy/CSOWNPDY.cpy, EXEC CICS READ -> CALL 'CICSREAD') once
      * per line of SCENARIOS.txt and writes one S| line per case.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. OWNDRV.
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT SCNFILE ASSIGN TO 'SCENARIOS.txt'
               ORGANIZATION IS LINE SEQUENTIAL.
           SELECT OUTFILE ASSIGN TO 'OWNCHK.out'
               ORGANIZATION IS LINE SEQUENTIAL.
       DATA DIVISION.
       FILE SECTION.
       FD SCNFILE.
       01 SCN-LINE.
          05 SCN-USER                  PIC X(08).
          05 FILLER                    PIC X(01).
          05 SCN-TYPE                  PIC X(01).
          05 FILLER                    PIC X(01).
          05 SCN-ACCT                  PIC X(11).
          05 FILLER                    PIC X(01).
          05 SCN-CARD                  PIC X(16).
          05 FILLER                    PIC X(01).
          05 SCN-LABEL                 PIC X(60).
       FD OUTFILE.
       01 OUT-LINE                     PIC X(132).
       WORKING-STORAGE SECTION.
       COPY COCOM01Y.
       COPY CSOWNWSY.
       01 WS-EOF                       PIC X VALUE 'N'.
       01 WS-VERDICT                   PIC X(07).
       PROCEDURE DIVISION.
       MAIN-PARA.
           OPEN INPUT SCNFILE OUTPUT OUTFILE
           PERFORM UNTIL WS-EOF = 'Y'
              READ SCNFILE
                 AT END MOVE 'Y' TO WS-EOF
                 NOT AT END
                    IF SCN-LINE(1:1) NOT = '#'
                       PERFORM ONE-CASE
                    END-IF
              END-READ
           END-PERFORM
           CLOSE SCNFILE OUTFILE
           STOP RUN.
       ONE-CASE.
           INITIALIZE CARDDEMO-COMMAREA
           MOVE SCN-USER               TO CDEMO-USER-ID
           MOVE SCN-TYPE               TO CDEMO-USER-TYPE
           MOVE SCN-ACCT               TO OWN-CHK-ACCT-ID-X
           MOVE SCN-CARD               TO OWN-CHK-CARD-NUM
           PERFORM 9900-CHECK-OWNERSHIP
              THRU 9900-CHECK-OWNERSHIP-EXIT
           IF OWN-ACCESS-GRANTED
              MOVE 'GRANTED'           TO WS-VERDICT
           ELSE
              MOVE 'DENIED'            TO WS-VERDICT
           END-IF
           MOVE SPACES                 TO OUT-LINE
           STRING 'S|' SCN-USER '|' SCN-TYPE '|' SCN-ACCT '|'
                  SCN-CARD '|' DELIMITED BY SIZE
                  WS-VERDICT DELIMITED BY SPACE
                  '|' DELIMITED BY SIZE
                  SCN-LABEL DELIMITED BY '  '
                  INTO OUT-LINE
           WRITE OUT-LINE.
       COPY CSOWNPDY.
