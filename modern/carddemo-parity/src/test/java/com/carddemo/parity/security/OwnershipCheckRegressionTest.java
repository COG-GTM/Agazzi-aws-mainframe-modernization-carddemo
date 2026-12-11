package com.carddemo.parity.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import com.carddemo.parity.ParityPaths;
import java.io.File;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;

/**
 * Regression for the missing object-level authorization in COACTVWC, COACTUPC, COCRDLIC and
 * COCRDUPC: runs {@code golden/security/OWNCHK/run.sh --verify}, which checks that the four
 * programs PERFORM the shared 9900-CHECK-OWNERSHIP (CSOWNPDY) before any account/card I/O and runs
 * the original paragraph under GnuCOBOL against the DUSRSECJ seed users (cross-customer, blank,
 * unknown and forged-admin users denied; admins and owners granted). Skipped when {@code cobc} is
 * missing, unless {@code CARDDEMO_REQUIRE_COBOL=true} (CI).
 */
@Tag("parity")
class OwnershipCheckRegressionTest {

  @Test
  void accountAndCardProgramsEnforceOwnership() throws Exception {
    boolean hasCobc = onPath("cobc");
    if ("true".equalsIgnoreCase(System.getenv("CARDDEMO_REQUIRE_COBOL"))) {
      assertThat(hasCobc).as("cobc on PATH").isTrue();
    }
    assumeTrue(hasCobc, "GnuCOBOL not installed");
    Path script =
        ParityPaths.modernRoot()
            .resolve("carddemo-parity/src/test/resources/golden/security/OWNCHK/run.sh");
    Process p =
        new ProcessBuilder("bash", script.toString(), "--verify")
            .directory(ParityPaths.modernRoot().toFile())
            .redirectErrorStream(true)
            .start();
    String log = new String(p.getInputStream().readAllBytes());
    assertThat(p.waitFor(10, TimeUnit.MINUTES)).isTrue();
    assertThat(p.exitValue()).as(log).isZero();
  }

  private static boolean onPath(String exe) {
    for (String dir : System.getenv().getOrDefault("PATH", "").split(File.pathSeparator)) {
      if (Files.isExecutable(Path.of(dir, exe))) {
        return true;
      }
    }
    return false;
  }
}
