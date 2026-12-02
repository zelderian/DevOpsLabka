package com.example.websecurity26.controller;

import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class HealthControllerTest {

    @Test
    void versionWorksWithoutFailRate() {
        HealthController controller = new HealthController("1.2.0", 0);
        assertThat(controller.version()).containsEntry("version", "1.2.0");
    }

    @Test
    void versionFailsWhenFailRateIsOne() {
        HealthController controller = new HealthController("1.2.0", 1.0);
        assertThatThrownBy(controller::version).isInstanceOf(ResponseStatusException.class);
    }
}
