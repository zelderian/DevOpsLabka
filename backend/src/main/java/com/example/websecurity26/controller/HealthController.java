package com.example.websecurity26.controller;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;
import java.util.Map;
import java.util.concurrent.ThreadLocalRandom;

@RestController
public class HealthController {
    private final String version;
    private final double failRate;

    public HealthController(@Value("${app.version:dev}") String version,
                            @Value("${app.fail-rate:0}") double failRate) {
        this.version = version;
        this.failRate = failRate;
    }

    @GetMapping("/health")
    public Map<String, String> health() {
        return Map.of("status", "UP", "version", version,
                "instance", System.getenv().getOrDefault("HOSTNAME", "local"));
    }

    @GetMapping("/version")
    public Map<String, String> version() {
        if (failRate > 0 && ThreadLocalRandom.current().nextDouble() < failRate) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Simulated failure (FAIL_RATE)");
        }
        return Map.of("version", version);
    }
}
