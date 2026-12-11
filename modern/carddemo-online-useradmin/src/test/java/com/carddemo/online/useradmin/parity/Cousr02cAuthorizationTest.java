package com.carddemo.online.useradmin.parity;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;

/**
 * Runs the original {@code app/cbl/COUSR02C.cbl} (transaction CU02) under GnuCOBOL with the CICS
 * stand-in in {@code src/test/cobol}: only an admin caller ({@code CDEMO-USRTYP-ADMIN}) may look up
 * or REWRITE a USRSEC record; anyone else is sent back to the main menu before any file access.
 */
@Tag("parity")
class Cousr02cAuthorizationTest {

  private static final Path COBOL = Path.of("src/test/cobol").toAbsolutePath();
  private static final Path WORK = Path.of("target/cousr02c-harness").toAbsolutePath();
  private static final List<String> MAP_FIELDS =
      List.of("USRIDINI", "FNAMEI", "LNAMEI", "PASSWDI", "USRTYPEI");
  private static final String ENTER = "E";
  private static final String PF3 = "3";
  private static final String PF5 = "5";

  @BeforeAll
  static void build() throws Exception {
    boolean hasCobc = onPath("cobc");
    if ("true".equalsIgnoreCase(System.getenv("CARDDEMO_REQUIRE_COBOL"))) {
      assertThat(hasCobc).as("cobc on PATH").isTrue();
    }
    assumeTrue(hasCobc, "GnuCOBOL not installed");
    Files.createDirectories(WORK);
    Files.write(
        WORK.resolve("usrsec.dat"),
        List.of(
            usrsec("ADMIN001", "ALICE", "ADMIN", "AAAAAAAA", "A"),
            usrsec("USER0001", "BOB", "USER", "UUUUUUUU", "U")));
    List<String> cmd =
        new ArrayList<>(
            List.of(
                "bash", COBOL.resolve("build-cics.sh").toString(), "COUSR02C", WORK.toString()));
    cmd.addAll(MAP_FIELDS);
    Process p = new ProcessBuilder(cmd).redirectErrorStream(true).start();
    String log = new String(p.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
    assertThat(p.waitFor(5, TimeUnit.MINUTES)).isTrue();
    assertThat(p.exitValue()).as(log).isZero();
  }

  @Test
  void regularUserCannotResetAnAdminsPasswordOrType() throws Exception {
    List<String> out =
        cu02(
            commarea("USER0001", "U", "1", ""),
            PF5,
            map("ADMIN001", "ALICE", "ADMIN", "ATTACKER", "A"));
    assertDenied(out);
  }

  @Test
  void regularUserCannotPromoteThemselvesToAdmin() throws Exception {
    List<String> out =
        cu02(
            commarea("USER0001", "U", "1", ""),
            PF3,
            map("USER0001", "BOB", "USER", "UUUUUUUU", "A"));
    assertDenied(out);
  }

  @Test
  void regularUserCannotLookUpAUserWithEnter() throws Exception {
    assertDenied(cu02(commarea("USER0001", "U", "1", ""), ENTER, map("ADMIN001", "", "", "", "")));
  }

  @Test
  void regularUserCannotLookUpAUserPreselectedInTheCommarea() throws Exception {
    assertDenied(cu02(commarea("USER0001", "U", "0", "ADMIN001"), ENTER, map("", "", "", "", "")));
  }

  @Test
  void callerWithoutAUserTypeIsDenied() throws Exception {
    List<String> out =
        cu02(
            commarea("USER0001", " ", "1", ""),
            PF5,
            map("ADMIN001", "ALICE", "ADMIN", "ATTACKER", "A"));
    assertDenied(out);
  }

  @Test
  void adminCanStillUpdateAUser() throws Exception {
    List<String> out =
        cu02(
            commarea("ADMIN001", "A", "1", ""),
            PF5,
            map("USER0001", "BOB", "RENAMED", "UUUUUUUU", "U"));
    assertThat(out)
        .contains("READ|USRSEC|USER0001")
        .contains(
            "REWRITE|USRSEC|"
                + usrsec("USER0001", "BOB", "RENAMED", "UUUUUUUU", "U").stripTrailing())
        .anyMatch(l -> l.startsWith("SEND|User USER0001 has been updated"))
        .noneMatch(l -> l.startsWith("XCTL|"));
  }

  private static void assertDenied(List<String> out) {
    assertThat(out)
        .as("CU02 output")
        .noneMatch(l -> l.startsWith("READ|") || l.startsWith("REWRITE|") || l.startsWith("SEND|"))
        .singleElement()
        .satisfies(
            l -> {
              String[] xctl = l.split("\\|", -1);
              assertThat(xctl[1]).isEqualTo("COMEN01C");
              assertThat(xctl[2]).as("COMMAREA passed to COMEN01C").startsWith("CU02COUSR02C");
              assertThat(xctl[2].substring(24, 32)).isEqualTo("USER0001");
            });
  }

  private static List<String> cu02(String commarea, String aid, Map<String, String> map)
      throws Exception {
    ProcessBuilder pb = new ProcessBuilder(WORK.resolve("COUSR02C").toString());
    Map<String, String> env = pb.environment();
    env.put("CICS_COMMAREA", commarea);
    env.put("CICS_EIBAID", aid);
    env.put("CICS_FILE_USRSEC", WORK.resolve("usrsec.dat").toString());
    map.forEach((field, value) -> env.put("MAP_" + field, value));
    Process p = pb.redirectErrorStream(true).start();
    String out = new String(p.getInputStream().readAllBytes(), StandardCharsets.ISO_8859_1);
    assertThat(p.waitFor(1, TimeUnit.MINUTES)).isTrue();
    assertThat(p.exitValue()).as(out).isZero();
    return out.lines().map(String::stripTrailing).filter(l -> !l.isEmpty()).toList();
  }

  private static Map<String, String> map(
      String userId, String first, String last, String password, String type) {
    return Map.of(
        "USRIDINI", userId, "FNAMEI", first, "LNAMEI", last, "PASSWDI", password, "USRTYPEI", type);
  }

  /** CARDDEMO-COMMAREA (COCOM01Y) followed by COUSR02C's CDEMO-CU02-INFO; all DISPLAY fields. */
  private static String commarea(String userId, String type, String context, String selected) {
    String general = " ".repeat(24) + pad(userId, 8) + pad(type, 1) + context;
    String rest =
        "0".repeat(9) + " ".repeat(75) + "0".repeat(11) + " " + "0".repeat(16) + " ".repeat(14);
    String cu02 = " ".repeat(16) + "0".repeat(8) + "N " + pad(selected, 8);
    return general + rest + cu02;
  }

  private static String usrsec(String id, String first, String last, String password, String type) {
    return pad(id, 8)
        + pad(first, 20)
        + pad(last, 20)
        + pad(password, 8)
        + pad(type, 1)
        + pad("", 23);
  }

  private static String pad(String s, int n) {
    return String.format("%-" + n + "s", s);
  }

  private static boolean onPath(String exe) {
    for (String d : System.getenv().getOrDefault("PATH", "").split(File.pathSeparator)) {
      if (Files.isExecutable(Path.of(d, exe))) {
        return true;
      }
    }
    return false;
  }
}
