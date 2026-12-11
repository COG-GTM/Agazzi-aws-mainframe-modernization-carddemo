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
      * USRPWD credential record (VSAM KSDS, key SEC-PWD-USR-ID).
      * Holds a salted, iterated SHA-256 password hash produced by
      * CSUTLPWH and the consecutive failed sign-on counter used for
      * account lockout. Cleartext passwords are never stored.
       01 SEC-PWD-DATA.
         05 SEC-PWD-USR-ID             PIC X(08).
         05 SEC-PWD-ALGO               PIC X(08).
           88 SEC-PWD-ALGO-SHA256I               VALUE 'SHA256I1'.
         05 SEC-PWD-SALT               PIC X(16).
         05 SEC-PWD-HASH               PIC X(64).
         05 SEC-PWD-FAIL-CNT           PIC 9(02).
         05 SEC-PWD-FILLER             PIC X(30).
