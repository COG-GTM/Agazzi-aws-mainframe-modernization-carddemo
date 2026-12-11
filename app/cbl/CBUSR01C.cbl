      ******************************************************************
      * Program     : CBUSR01C.CBL
      * Application : CardDemo
      * Type        : BATCH COBOL Program
      * Function    : Move USRSEC passwords into salted hashes (USRPWD)
      ******************************************************************
      * Copyright Amazon.com, Inc. or its affiliates.                   
      * All Rights Reserved.                                            
      *                                                                 
      * Licensed under the Apache License, Version 2.0 (the "License"). 
      * You may not use this file except in compliance with the License.
      * You may obtain a copy of the License at                         
      *                                                                 
      *    http://www.apache.org/licenses/LICENSE-2.0                   
      *                                                                 
      * Unless required by applicable law or agreed to in writing,      
      * software distributed under the License is distributed on an     
      * "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    
      * either express or implied. See the License for the specific     
      * language governing permissions and limitations under the License
      ****************************************************************** 
      * For every USRSEC record that still carries a cleartext
      * SEC-USR-PWD, store a salted hash (CSUTLPWH) with a zero failed
      * sign-on counter in USRPWD, then blank SEC-USR-PWD in USRSEC.
      * Records already converted are skipped, so the job can be rerun.
      ******************************************************************
       IDENTIFICATION DIVISION.
       PROGRAM-ID.    CBUSR01C.
       AUTHOR.        AWS.

       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT USRSEC-FILE ASSIGN TO USRSEC
                  ORGANIZATION IS INDEXED
                  ACCESS MODE  IS SEQUENTIAL
                  RECORD KEY   IS FD-USRSEC-ID
                  FILE STATUS  IS USRSEC-STATUS.
      *
           SELECT OPTIONAL USRPWD-FILE ASSIGN TO USRPWD
                  ORGANIZATION IS INDEXED
                  ACCESS MODE  IS RANDOM
                  RECORD KEY   IS FD-USRPWD-ID
                  FILE STATUS  IS USRPWD-STATUS.
      *
       DATA DIVISION.
       FILE SECTION.
       FD  USRSEC-FILE.
       01  FD-USRSEC-REC.
           05 FD-USRSEC-ID                      PIC X(08).
           05 FD-USRSEC-DATA                    PIC X(72).
       FD  USRPWD-FILE.
       01  FD-USRPWD-REC.
           05 FD-USRPWD-ID                      PIC X(08).
           05 FD-USRPWD-DATA                    PIC X(120).
       WORKING-STORAGE SECTION.

       COPY CSUSR01Y.
       COPY CSUSR02Y.
       COPY CSPWH01Y.

       01  USRSEC-STATUS           PIC X(02).
       01  USRPWD-STATUS           PIC X(02).
       01  END-OF-FILE             PIC X(01)    VALUE 'N'.
           88  END-OF-USRSEC                    VALUE 'Y'.
       01  WS-CONVERTED            PIC 9(07)    VALUE 0.
       01  WS-SKIPPED              PIC 9(07)    VALUE 0.
       01  ABCODE                  PIC S9(9) BINARY.
       01  TIMING                  PIC S9(9) BINARY.

       PROCEDURE DIVISION.
           DISPLAY 'START OF EXECUTION OF PROGRAM CBUSR01C'

           OPEN I-O USRSEC-FILE
           IF USRSEC-STATUS NOT = '00'
               DISPLAY 'ERROR OPENING USRSEC: ' USRSEC-STATUS
               PERFORM 9999-ABEND-PROGRAM
           END-IF
           OPEN I-O USRPWD-FILE
           IF USRPWD-STATUS NOT = '00' AND NOT = '05'
               DISPLAY 'ERROR OPENING USRPWD: ' USRPWD-STATUS
               PERFORM 9999-ABEND-PROGRAM
           END-IF

           PERFORM UNTIL END-OF-USRSEC
               READ USRSEC-FILE INTO SEC-USER-DATA
                   AT END
                       SET END-OF-USRSEC TO TRUE
                   NOT AT END
                       PERFORM 1000-CONVERT-USER
               END-READ
               IF USRSEC-STATUS NOT = '00' AND NOT = '10'
                   DISPLAY 'ERROR READING USRSEC: ' USRSEC-STATUS
                   PERFORM 9999-ABEND-PROGRAM
               END-IF
           END-PERFORM

           CLOSE USRSEC-FILE
           IF USRSEC-STATUS NOT = '00'
               DISPLAY 'ERROR CLOSING USRSEC: ' USRSEC-STATUS
               PERFORM 9999-ABEND-PROGRAM
           END-IF
           CLOSE USRPWD-FILE
           IF USRPWD-STATUS NOT = '00'
               DISPLAY 'ERROR CLOSING USRPWD: ' USRPWD-STATUS
               PERFORM 9999-ABEND-PROGRAM
           END-IF

           DISPLAY 'USERS CONVERTED : ' WS-CONVERTED
           DISPLAY 'USERS SKIPPED   : ' WS-SKIPPED
           DISPLAY 'END OF EXECUTION OF PROGRAM CBUSR01C'

           GOBACK.

      *---------------------------------------------------------------*
       1000-CONVERT-USER.
           IF SEC-USR-PWD = SPACES OR LOW-VALUES
               ADD 1 TO WS-SKIPPED
           ELSE
               INITIALIZE SEC-PWD-DATA
               MOVE SEC-USR-ID           TO SEC-PWD-USR-ID
               SET SEC-PWD-ALGO-SHA256I  TO TRUE
               SET PWH-FN-NEWSALT        TO TRUE
               CALL 'CSUTLPWH' USING PWH-AREA
               IF PWH-RC-OK
                   SET PWH-FN-HASH       TO TRUE
                   MOVE FUNCTION UPPER-CASE(SEC-USR-PWD)
                                         TO PWH-PASSWORD
                   CALL 'CSUTLPWH' USING PWH-AREA
                   MOVE SPACES           TO PWH-PASSWORD
               END-IF
               IF NOT PWH-RC-OK
                   DISPLAY 'ERROR HASHING PASSWORD FOR USER: '
                           SEC-USR-ID
                   PERFORM 9999-ABEND-PROGRAM
               END-IF
               MOVE PWH-SALT             TO SEC-PWD-SALT
               MOVE PWH-HASH             TO SEC-PWD-HASH

               WRITE FD-USRPWD-REC FROM SEC-PWD-DATA
                   INVALID KEY
                       REWRITE FD-USRPWD-REC FROM SEC-PWD-DATA
               END-WRITE
               IF USRPWD-STATUS NOT = '00'
                   DISPLAY 'ERROR WRITING USRPWD: ' USRPWD-STATUS
                   PERFORM 9999-ABEND-PROGRAM
               END-IF

               MOVE SPACES               TO SEC-USR-PWD
               REWRITE FD-USRSEC-REC FROM SEC-USER-DATA
               IF USRSEC-STATUS NOT = '00'
                   DISPLAY 'ERROR REWRITING USRSEC: ' USRSEC-STATUS
                   PERFORM 9999-ABEND-PROGRAM
               END-IF
               ADD 1 TO WS-CONVERTED
           END-IF.

      *---------------------------------------------------------------*
       9999-ABEND-PROGRAM.
           DISPLAY 'ABENDING PROGRAM'
           MOVE 0 TO TIMING
           MOVE 999 TO ABCODE
           CALL 'CEE3ABD' USING ABCODE, TIMING.
