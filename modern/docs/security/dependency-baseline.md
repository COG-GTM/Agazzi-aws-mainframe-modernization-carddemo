# Baseline CVE delle dipendenze

## Stato attuale

L'upgrade Fase 0 a Spring Boot **3.5.16** ha chiuso la baseline a rischio accettato del 3.3.5 (62 CVE,
scaduta il 2026-11-30). Qualsiasi CVE HIGH/CRITICAL (Trivy, `--ignore-unfixed`) o con CVSS ≥ 7
(Dependency-Check) non elencata qui fa fallire `modern-security.yml`.

### CVE senza fix sulla linea 3.5 (scadenza 2027-06-30)

Spring Boot 3.5.16 è l'ultima release OSS della linea 3.x: Spring Framework 6.2.19, Spring Security 6.5.11 e
Spring Data JPA 3.5.13 hanno CVE corrette solo in Framework 7.0.9 / Security 7.0.7 / Data JPA 4.0.7, cioè
con **Spring Boot 4**. Sono soppresse, versione esatta, in `dependency-check-suppressions.xml` (sezione 2) e
`trivyignore`, perché riguardano funzioni che CardDemo non usa (verificato con grep su `modern/`):

| CVE | Componente | Funzione vulnerabile | Uso in CardDemo |
|---|---|---|---|
| 47884 | Framework | `XsltView` | nessuna vista server-side (REST + SPA React) |
| 47890, 59313 | Framework | SSE con view fragments / functional endpoints | nessun `SseEmitter`, `RouterFunction` |
| 47885, 47889, 47891, 47892, 47893 | Framework | WebFlux | solo Spring MVC |
| 47888 | Framework | RSocket | non presente |
| 47883, 47887 | Framework | `UrlHandlerFilter`, `UrlFileNameViewController` | non usati |
| 47886, 59283 | Framework | SpEL valutato da input utente | nessun `ExpressionParser` |
| 59282 | Framework | data binding di property path utente | i controller ricevono `@RequestBody` JSON o parametri scalari (`@PathVariable`), mai binding di oggetti da form/query |
| 59281, 59280, 59314 | Framework | `EscapedErrors`, FreeMarker, `ContentDisposition` | non usati |
| 59270, 41707, 47841, 47842 | Security | LDAP embedded, DPoP, WebAuthn, `AesBytesEncryptor` | non usati |
| 59276 | Security | confronti non a tempo costante | **rischio accettato** (attacco di timing remoto) |
| 47834 | Data JPA | `Sort` da input non fidato | solo `Sort`/`Pageable` letterali |

Correzione definitiva: upgrade a Spring Boot 4 (Framework 7, Security 7, Jackson 3, Batch 6), poi svuotare
la sezione 2 e `trivyignore`.

Sei librerie sono fissate in `modern/pom.xml` sopra la versione del BOM Boot 3.5.16, alla patch più
recente della stessa linea, perché quella del BOM ha ancora CVE note:

| Componente | Baseline (Boot 3.3.5) | BOM Boot 3.5.16 | Versione in uso | Gestita da |
|---|---|---|---|---|
| `spring-boot` | 3.3.5 | 3.5.16 | 3.5.16 | POM padre |
| `spring-webmvc`, `spring-core`, `spring-expression` | 6.1.14 | 6.2.19 | 6.2.19 | BOM Spring Boot |
| `spring-security-web` / `-crypto` | 6.3.4 | 6.5.11 | 6.5.11 | BOM Spring Boot |
| `spring-data-commons` | 3.3.5 | 3.5.13 | 3.5.13 | BOM Spring Boot |
| `micrometer-core` | 1.13.6 | 1.15.12 | 1.15.12 | BOM Spring Boot |
| `tomcat-embed-core` | 10.1.31 | 10.1.55 | **10.1.62** | `tomcat.version` |
| `netty-*` (AWS SDK) | 4.1.114 | 4.1.135 | **4.1.141** | `netty.version` |
| `jackson-core` / `-databind` | 2.17.2 | 2.21.4 | **2.21.9** | `jackson-bom.version` |
| `postgresql` (pgjdbc) | 42.7.4 | 42.7.11 | **42.7.15** | `postgresql.version` |
| `httpclient5` / `httpcore5` | — | 5.5.2 / 5.3.6 | **5.6.5 / 5.4.4** | `httpclient5.version`, `httpcore5.version` |
| `log4j-api` | 2.23.1 | 2.24.3 | **2.25.6** | `log4j2.version` |
| `spring-cloud-aws` | 3.2.1 | — | 3.4.2 | `spring-cloud-aws.version` |
| AWS SDK v2 | 2.28.29 | — | 2.60.0 | `awssdk.version` |
| `pebble` (Go, immagine base) | 1.27.1 | — | rebuild con `--pull` di `eclipse-temurin:21-jre` | Dockerfile |

Quando un nuovo Boot 3.5.x porta una versione ≥ di quelle fissate, rimuovere l'override corrispondente.

## Storia

Quando è stato introdotto il gate (Fase 5C, 2026-10-19) lo stack Fase 0 (BOM Spring Boot 3.3.5) conteneva
62 CVE HIGH/CRITICAL reali. Per non bloccare i 17 workstream erano state soppresse una per una, con
scadenza 2026-11-30, in attesa dell'upgrade di Boot. Il DB NVD di Dependency-Check arriva dal mirror dei
feed JSON del progetto Dependency-Check (`dependency-check.github.io/DependencyCheck_Builder/nvd_cache/`):
senza `NVD_API_KEY` l'API NVD è troppo lenta.
