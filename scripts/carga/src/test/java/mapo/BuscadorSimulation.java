package mapo;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

/**
 * Lo que hace una persona en /buscador, contra mapo_core: escribe una pregunta (interpretar), la
 * resuelve y, si es "dónde poner", pide las zonas candidatas. Las preguntas son las 102 de la
 * sesión 51 (preguntas.json, de correr.sh). La carga sube por escalones de llegadas por segundo:
 * CARGA_BASE, CARGA_PASO, CARGA_ESCALONES y CARGA_MINUTOS (de cada escalón).
 */
public class BuscadorSimulation extends Simulation {

  static double num(String clave, double omision) {
    String v = System.getenv(clave);
    return v == null || v.isBlank() ? omision : Double.parseDouble(v);
  }

  HttpProtocolBuilder protocolo = http
      .baseUrl(System.getenv().getOrDefault("CARGA_URL", "http://mapo_core:8010"))
      .contentTypeHeader("application/json")
      .acceptHeader("application/json");

  ScenarioBuilder persona = scenario("buscador")
      .feed(jsonFile("preguntas.json").random())
      .exec(http("interpretar").post("/buscador/interpretar")
          .body(StringBody("{\"texto\": #{texto.jsonStringify()}, \"cve_ent\": \"#{cve_ent}\"}"))
          .check(status().is(200))
          .check(jsonPath("$.plantilla").saveAs("plantilla"))
          .check(jsonPath("$.plantilla.intencion").optional().saveAs("intencion"))
          .check(jmesPath("length(faltan)").ofInt().saveAs("faltan")))
      .pause(2, 6)
      .doIf(s -> s.getInt("faltan") == 0).then(
          exec(http("resolver").post("/buscador/resolver")
              .body(StringBody("{\"cve_ent\": \"#{cve_ent}\", \"plantilla\": #{plantilla}}"))
              .check(status().is(200)))
          .doIf(s -> "donde_poner".equals(s.getString("intencion"))).then(
              pause(3, 8)
              .exec(http("zonas").post("/buscador/zonas")
                  .body(StringBody("{\"cve_ent\": \"#{cve_ent}\", \"plantilla\": #{plantilla}}"))
                  .check(status().is(200)))));

  {
    double base = num("CARGA_BASE", 0.2);
    double paso = num("CARGA_PASO", 0.2);
    int escalones = (int) num("CARGA_ESCALONES", 5);
    double minutos = num("CARGA_MINUTOS", 2);
    setUp(persona.injectOpen(
            incrementUsersPerSec(paso)
                .times(escalones)
                .eachLevelLasting(java.time.Duration.ofSeconds((long) (minutos * 60)))
                .separatedByRampsLasting(10)
                .startingFrom(base)))
        .protocols(protocolo)
        .maxDuration(java.time.Duration.ofMinutes(40));
  }
}
