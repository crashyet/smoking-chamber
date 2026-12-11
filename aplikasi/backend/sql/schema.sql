-- SmokeMon: skema database MySQL untuk riwayat IoT Smoking Chamber.
-- Semua waktu disimpan dalam UTC.

CREATE DATABASE IF NOT EXISTS smokemon
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE smokemon;
SET time_zone = '+00:00';

-- Unit smoking chamber.
CREATE TABLE IF NOT EXISTS units (
  id          VARCHAR(16)  NOT NULL PRIMARY KEY,
  name        VARCHAR(64)  NOT NULL,
  created_at  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB;

-- Pengaturan terakhir yang disimpan per unit.
CREATE TABLE IF NOT EXISTS settings (
  unit_id      VARCHAR(16) NOT NULL PRIMARY KEY,
  max_temp     SMALLINT    NOT NULL DEFAULT 240,
  max_rpm      SMALLINT    NOT NULL DEFAULT 2200,
  auto_cutoff  TINYINT(1)  NOT NULL DEFAULT 1,
  alarm_sound  TINYINT(1)  NOT NULL DEFAULT 1,
  soft_start   TINYINT(1)  NOT NULL DEFAULT 1,
  rpm_step     SMALLINT    NOT NULL DEFAULT 50,
  updated_at   DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                 ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_settings_unit FOREIGN KEY (unit_id) REFERENCES units(id)
) ENGINE=InnoDB;

-- Status kontrol terakhir (dipulihkan saat aplikasi dibuka lagi).
CREATE TABLE IF NOT EXISTS control_state (
  unit_id      VARCHAR(16) NOT NULL PRIMARY KEY,
  master_on    TINYINT(1)  NOT NULL DEFAULT 0,
  heater_on    TINYINT(1)  NOT NULL DEFAULT 1,
  motor_on     TINYINT(1)  NOT NULL DEFAULT 1,
  temp_target  SMALLINT    NOT NULL DEFAULT 185,
  rpm_target   SMALLINT    NOT NULL DEFAULT 1450,
  updated_at   DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                 ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_control_unit FOREIGN KEY (unit_id) REFERENCES units(id)
) ENGINE=InnoDB;

-- Rekaman sensor berkala (riwayat suhu & RPM untuk grafik).
CREATE TABLE IF NOT EXISTS telemetry (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  unit_id      VARCHAR(16)  NOT NULL,
  recorded_at  DATETIME(3)  NOT NULL,
  temp_actual  DECIMAL(5,1) NOT NULL,
  temp_target  SMALLINT     NOT NULL,
  rpm_actual   SMALLINT     NOT NULL,
  rpm_target   SMALLINT     NOT NULL,
  master_on    TINYINT(1)   NOT NULL,
  heater_on    TINYINT(1)   NOT NULL,
  motor_on     TINYINT(1)   NOT NULL,
  watts        SMALLINT     NOT NULL,
  KEY idx_telemetry_unit_time (unit_id, recorded_at),
  CONSTRAINT fk_telemetry_unit FOREIGN KEY (unit_id) REFERENCES units(id)
) ENGINE=InnoDB;

-- Log semua aktivitas: perubahan kontrol, pengaturan, alarm, sistem.
CREATE TABLE IF NOT EXISTS activity_log (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  unit_id     VARCHAR(16)  NOT NULL,
  created_at  DATETIME(3)  NOT NULL,
  category    ENUM('control','setting','alarm','system') NOT NULL,
  message     VARCHAR(255) NOT NULL,
  source      VARCHAR(64)  NOT NULL,
  KEY idx_log_unit_time (unit_id, created_at),
  CONSTRAINT fk_log_unit FOREIGN KEY (unit_id) REFERENCES units(id)
) ENGINE=InnoDB;

-- Kejadian alarm suhu berlebih.
CREATE TABLE IF NOT EXISTS alarms (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  unit_id       VARCHAR(16)  NOT NULL,
  triggered_at  DATETIME(3)  NOT NULL,
  alarm_type    VARCHAR(32)  NOT NULL DEFAULT 'overheat',
  temp_actual   DECIMAL(5,1) NOT NULL,
  max_temp      SMALLINT     NOT NULL,
  rpm_actual    SMALLINT     NOT NULL,
  sensor        VARCHAR(64)  NOT NULL,
  auto_cutoff   TINYINT(1)   NOT NULL DEFAULT 0,
  muted_at      DATETIME(3)  NULL,
  stopped_at    DATETIME(3)  NULL,
  resolved_at   DATETIME(3)  NULL,
  KEY idx_alarm_unit_time (unit_id, triggered_at),
  CONSTRAINT fk_alarm_unit FOREIGN KEY (unit_id) REFERENCES units(id)
) ENGINE=InnoDB;

INSERT IGNORE INTO units (id, name) VALUES ('A-04', 'Smoking Chamber A-04');
INSERT IGNORE INTO settings (unit_id) VALUES ('A-04');
INSERT IGNORE INTO control_state (unit_id) VALUES ('A-04');
