      * Harness-only loader for the CBUSR01C test: HX_MODE=LOAD builds
      * the USRSEC indexed file from usrsec.txt; HX_MODE=UNLOAD writes
      * USRSEC and USRPWD back to usrsec.txt and usrpwd.txt.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. HXKSDS.
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT USRSEC-FILE ASSIGN TO USRSEC
                  ORGANIZATION IS INDEXED ACCESS MODE IS SEQUENTIAL
                  RECORD KEY IS USRSEC-ID.
           SELECT OPTIONAL USRPWD-FILE ASSIGN TO USRPWD
                  ORGANIZATION IS INDEXED ACCESS MODE IS SEQUENTIAL
                  RECORD KEY IS USRPWD-ID.
           SELECT SEC-TXT ASSIGN TO 'usrsec.txt'
                  ORGANIZATION IS LINE SEQUENTIAL.
           SELECT PWD-TXT ASSIGN TO 'usrpwd.txt'
                  ORGANIZATION IS LINE SEQUENTIAL.
       DATA DIVISION.
       FILE SECTION.
       FD USRSEC-FILE.
       01 USRSEC-REC.
          05 USRSEC-ID   PIC X(08).
          05 FILLER      PIC X(72).
       FD USRPWD-FILE.
       01 USRPWD-REC.
          05 USRPWD-ID   PIC X(08).
          05 FILLER      PIC X(120).
       FD SEC-TXT.
       01 SEC-LINE       PIC X(80).
       FD PWD-TXT.
       01 PWD-LINE       PIC X(128).
       WORKING-STORAGE SECTION.
       01 WS-MODE        PIC X(08).
       01 WS-EOF         PIC X VALUE 'N'.
       PROCEDURE DIVISION.
           ACCEPT WS-MODE FROM ENVIRONMENT 'HX_MODE'
           IF WS-MODE = 'LOAD'
               OPEN INPUT SEC-TXT OUTPUT USRSEC-FILE
               PERFORM UNTIL WS-EOF = 'Y'
                   READ SEC-TXT
                       AT END MOVE 'Y' TO WS-EOF
                       NOT AT END WRITE USRSEC-REC FROM SEC-LINE
                   END-READ
               END-PERFORM
               CLOSE SEC-TXT USRSEC-FILE
           ELSE
               OPEN INPUT USRSEC-FILE OUTPUT SEC-TXT
               PERFORM UNTIL WS-EOF = 'Y'
                   READ USRSEC-FILE
                       AT END MOVE 'Y' TO WS-EOF
                       NOT AT END WRITE SEC-LINE FROM USRSEC-REC
                   END-READ
               END-PERFORM
               CLOSE USRSEC-FILE SEC-TXT
               MOVE 'N' TO WS-EOF
               OPEN INPUT USRPWD-FILE OUTPUT PWD-TXT
               PERFORM UNTIL WS-EOF = 'Y'
                   READ USRPWD-FILE
                       AT END MOVE 'Y' TO WS-EOF
                       NOT AT END WRITE PWD-LINE FROM USRPWD-REC
                   END-READ
               END-PERFORM
               CLOSE USRPWD-FILE PWD-TXT
           END-IF
           GOBACK.
