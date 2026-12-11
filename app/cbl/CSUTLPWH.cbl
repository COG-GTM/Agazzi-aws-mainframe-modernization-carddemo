      ******************************************************************
      * Program     : CSUTLPWH.CBL
      * Application : CardDemo
      * Type        : COBOL Subprogram (CICS and batch)
      * Function    : Salted password hashing for USRPWD credentials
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
      * Hash = SHA-256 iterated WS-ITERATIONS times:
      *   D(1) = SHA256(SALT || PASSWORD)
      *   D(n) = SHA256(SALT || D(n-1))
      * SALT is 16 hex characters from the ICSF random number
      * generator (CSNBRNG); digests come from ICSF one-way hash
      * (CSNBOWH). PWH-HASH holds the final digest as 64 hex chars.
      * Verification compares every byte so timing does not depend on
      * where the first mismatch occurs.
      ******************************************************************
       IDENTIFICATION DIVISION.
       PROGRAM-ID. CSUTLPWH.
       AUTHOR.     AWS.

       ENVIRONMENT DIVISION.
       CONFIGURATION SECTION.

       DATA DIVISION.
       WORKING-STORAGE SECTION.

       01 WS-ICSF.
         05 WS-ICSF-RC                 PIC S9(09) COMP-5.
         05 WS-ICSF-REASON             PIC S9(09) COMP-5.
         05 WS-EXIT-DATA-LEN           PIC S9(09) COMP-5 VALUE 0.
         05 WS-EXIT-DATA               PIC X(04)  VALUE SPACES.
         05 WS-RULE-COUNT              PIC S9(09) COMP-5 VALUE 2.
         05 WS-RULE-ARRAY              PIC X(16)
                                       VALUE 'SHA-256 ONLY    '.
         05 WS-TEXT-LEN                PIC S9(09) COMP-5.
         05 WS-CHAIN-LEN               PIC S9(09) COMP-5 VALUE 128.
         05 WS-CHAIN-VECTOR            PIC X(128).
         05 WS-HASH-LEN                PIC S9(09) COMP-5 VALUE 32.
         05 WS-RNG-FORM                PIC X(08)  VALUE 'RANDOM  '.

       01 WS-TEXT.
         05 WS-TEXT-SALT               PIC X(16).
         05 WS-TEXT-DATA               PIC X(32).

       01 WS-VARIABLES.
         05 WS-DIGEST                  PIC X(32).
         05 WS-RANDOM                  PIC X(08).
         05 WS-HEX-DIGITS              PIC X(16)
                                       VALUE '0123456789ABCDEF'.
         05 WS-ITERATIONS              PIC S9(04) COMP VALUE 1000.
         05 WS-ITER                    PIC S9(04) COMP.
         05 WS-IDX                     PIC S9(04) COMP.
         05 WS-OUT                     PIC S9(04) COMP.
         05 WS-BYTE                    PIC S9(04) COMP.
         05 WS-HI                      PIC S9(04) COMP.
         05 WS-LO                      PIC S9(04) COMP.
         05 WS-DIFF-CNT                PIC S9(04) COMP.
         05 WS-HEX-IN                  PIC X(32).
         05 WS-HEX-IN-LEN              PIC S9(04) COMP.
         05 WS-HEX-OUT                 PIC X(64).

       LINKAGE SECTION.
       COPY CSPWH01Y.

       PROCEDURE DIVISION USING PWH-AREA.
       MAIN-PARA.

           SET PWH-RC-OK TO TRUE

           EVALUATE TRUE
               WHEN PWH-FN-NEWSALT
                   PERFORM NEW-SALT
               WHEN PWH-FN-HASH
                   PERFORM HASH-PASSWORD
               WHEN PWH-FN-VERIFY
                   PERFORM HASH-PASSWORD
                   IF PWH-RC-OK
                       PERFORM COMPARE-HASH
                   END-IF
               WHEN OTHER
                   SET PWH-RC-ERROR TO TRUE
           END-EVALUATE

           GOBACK.

      *----------------------------------------------------------------*
      *                      NEW-SALT
      *----------------------------------------------------------------*
       NEW-SALT.

           CALL 'CSNBRNG' USING WS-ICSF-RC
                                WS-ICSF-REASON
                                WS-EXIT-DATA-LEN
                                WS-EXIT-DATA
                                WS-RNG-FORM
                                WS-RANDOM

           IF WS-ICSF-RC NOT = 0
               SET PWH-RC-ERROR TO TRUE
           ELSE
               MOVE WS-RANDOM TO WS-HEX-IN
               MOVE 8         TO WS-HEX-IN-LEN
               PERFORM TO-HEX
               MOVE WS-HEX-OUT(1:16) TO PWH-SALT
           END-IF.

      *----------------------------------------------------------------*
      *                      HASH-PASSWORD
      *----------------------------------------------------------------*
       HASH-PASSWORD.

           IF PWH-SALT = SPACES OR LOW-VALUES
               SET PWH-RC-ERROR TO TRUE
           ELSE
               MOVE PWH-SALT     TO WS-TEXT-SALT
               MOVE PWH-PASSWORD TO WS-TEXT-DATA
               MOVE 24           TO WS-TEXT-LEN
               PERFORM ONE-WAY-HASH
               PERFORM VARYING WS-ITER FROM 2 BY 1
                       UNTIL WS-ITER > WS-ITERATIONS
                          OR NOT PWH-RC-OK
                   MOVE WS-DIGEST TO WS-TEXT-DATA
                   MOVE 48        TO WS-TEXT-LEN
                   PERFORM ONE-WAY-HASH
               END-PERFORM
           END-IF

           IF PWH-RC-OK
               MOVE WS-DIGEST TO WS-HEX-IN
               MOVE 32        TO WS-HEX-IN-LEN
               PERFORM TO-HEX
               MOVE WS-HEX-OUT TO PWH-HASH
           ELSE
               MOVE SPACES     TO PWH-HASH
           END-IF

           MOVE SPACES TO WS-TEXT-DATA.

      *----------------------------------------------------------------*
      *                      ONE-WAY-HASH
      *----------------------------------------------------------------*
       ONE-WAY-HASH.

           MOVE LOW-VALUES TO WS-CHAIN-VECTOR
           CALL 'CSNBOWH' USING WS-ICSF-RC
                                WS-ICSF-REASON
                                WS-EXIT-DATA-LEN
                                WS-EXIT-DATA
                                WS-RULE-COUNT
                                WS-RULE-ARRAY
                                WS-TEXT-LEN
                                WS-TEXT
                                WS-CHAIN-LEN
                                WS-CHAIN-VECTOR
                                WS-HASH-LEN
                                WS-DIGEST

           IF WS-ICSF-RC NOT = 0
               SET PWH-RC-ERROR TO TRUE
           END-IF.

      *----------------------------------------------------------------*
      *                      COMPARE-HASH
      *----------------------------------------------------------------*
       COMPARE-HASH.

           MOVE ZEROS TO WS-DIFF-CNT
           PERFORM VARYING WS-IDX FROM 1 BY 1 UNTIL WS-IDX > 64
               IF PWH-HASH(WS-IDX:1) NOT = PWH-EXPECTED(WS-IDX:1)
                   ADD 1 TO WS-DIFF-CNT
               END-IF
           END-PERFORM

           IF WS-DIFF-CNT > 0 OR PWH-EXPECTED = SPACES
               SET PWH-RC-MISMATCH TO TRUE
           END-IF.

      *----------------------------------------------------------------*
      *                      TO-HEX
      *----------------------------------------------------------------*
       TO-HEX.

           MOVE SPACES TO WS-HEX-OUT
           MOVE 1      TO WS-OUT
           PERFORM VARYING WS-IDX FROM 1 BY 1
                   UNTIL WS-IDX > WS-HEX-IN-LEN
               COMPUTE WS-BYTE = FUNCTION ORD(WS-HEX-IN(WS-IDX:1)) - 1
               DIVIDE WS-BYTE BY 16 GIVING WS-HI REMAINDER WS-LO
               MOVE WS-HEX-DIGITS(WS-HI + 1:1) TO WS-HEX-OUT(WS-OUT:1)
               MOVE WS-HEX-DIGITS(WS-LO + 1:1)
                                         TO WS-HEX-OUT(WS-OUT + 1:1)
               ADD 2 TO WS-OUT
           END-PERFORM.
