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
      * Parameter block for CSUTLPWH (salted password hashing).
      *   SALT : generate a new random PWH-SALT
      *   HASH : PWH-HASH = hash of PWH-PASSWORD with PWH-SALT
      *   VRFY : compare hash of PWH-PASSWORD with PWH-EXPECTED
       01 PWH-AREA.
         05 PWH-FUNCTION               PIC X(04).
           88 PWH-FN-NEWSALT                     VALUE 'SALT'.
           88 PWH-FN-HASH                        VALUE 'HASH'.
           88 PWH-FN-VERIFY                      VALUE 'VRFY'.
         05 PWH-RC                     PIC X(02).
           88 PWH-RC-OK                          VALUE '00'.
           88 PWH-RC-MISMATCH                    VALUE '04'.
           88 PWH-RC-ERROR                       VALUE '12'.
         05 PWH-PASSWORD               PIC X(08).
         05 PWH-SALT                   PIC X(16).
         05 PWH-HASH                   PIC X(64).
         05 PWH-EXPECTED               PIC X(64).
