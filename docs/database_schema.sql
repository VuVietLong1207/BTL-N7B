-- =========================================================================
-- DATABASE SCHEMA FOR NOTIFICATION SERVICE (B7)
-- Supports both PostgreSQL and MySQL.
-- Standard tables to store alerts, inbound events, notification logs, 
-- analytics data, and channel configurations.
-- =========================================================================

-- -------------------------------------------------------------------------
-- 1. TABLE: channels_config (Cấu hình động cho các kênh thông báo)
-- -------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS channels_config (
    channel_name VARCHAR(50) PRIMARY KEY, -- 'telegram', 'discord', 'email', 'sms', 'zalo'
    is_mock BOOLEAN DEFAULT TRUE NOT NULL,
    config_data JSON,                      -- Lưu token, webhook URL, SMTP host/port dưới dạng JSON
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- -------------------------------------------------------------------------
-- 2. TABLE: alerts (Lưu thông tin cảnh báo cốt lõi)
-- -------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS alerts (
    alert_id VARCHAR(50) PRIMARY KEY,      -- UUID từ B6 hoặc tự sinh
    severity VARCHAR(20) NOT NULL,         -- 'LOW', 'MEDIUM', 'HIGH', 'CRITICAL'
    message VARCHAR(500) NOT NULL,         -- Nội dung thông tin cảnh báo
    target VARCHAR(100) NOT NULL,          -- Nhóm chức năng tiếp nhận (ví dụ: 'security_team')
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

-- -------------------------------------------------------------------------
-- 3. TABLE: inbound_events (Lưu sự kiện hệ thống nhận được để chống trùng lặp)
-- -------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS inbound_events (
    event_id VARCHAR(50) PRIMARY KEY,      -- UUID của sự kiện đầu vào
    event_type VARCHAR(100) NOT NULL,      -- Ví dụ: 'core.alert.created'
    source VARCHAR(100) NOT NULL,          -- Service phát sự kiện (ví dụ: 'core-business-b6')
    correlation_id VARCHAR(50) NULL,       -- ID liên kết tracing toàn hệ thống
    occurred_at TIMESTAMP NOT NULL,        -- Thời điểm sự kiện xảy ra ở service nguồn
    alert_id VARCHAR(50) NOT NULL,         -- FK liên kết bảng alerts
    received_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    FOREIGN KEY (alert_id) REFERENCES alerts(alert_id) ON DELETE CASCADE
);

-- -------------------------------------------------------------------------
-- 4. TABLE: notification_logs (Nhật ký gửi thông báo chi tiết)
-- -------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS notification_logs (
    ticket_id VARCHAR(50) NOT NULL,        -- UUID chung cho mỗi lượt trigger notification
    event_id VARCHAR(50) NOT NULL,         -- FK liên kết bảng inbound_events
    alert_id VARCHAR(50) NOT NULL,         -- FK liên kết bảng alerts
    channel VARCHAR(50) NOT NULL,          -- Kênh gửi tin: 'telegram', 'discord', 'email', 'sms', 'zalo'
    status VARCHAR(50) NOT NULL,           -- Trạng thái: 'delivered', 'failed', 'duplicate_ignored'
    retry_count INT DEFAULT 0 NOT NULL,
    error_message TEXT NULL,               -- Chi tiết lỗi nếu gửi thất bại
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    PRIMARY KEY (ticket_id, channel),
    FOREIGN KEY (alert_id) REFERENCES alerts(alert_id) ON DELETE CASCADE
);

-- -------------------------------------------------------------------------
-- 5. TABLE: analytics_inbound_signals (Nhật ký nhận batch export logs từ B6)
-- -------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS analytics_inbound_signals (
    id SERIAL PRIMARY KEY,                 -- ID tự tăng (MySQL: INT AUTO_INCREMENT PRIMARY KEY)
    log_type VARCHAR(50) NOT NULL,         -- 'ACCESS' hoặc 'FIRE_ALARM'
    occurred_at TIMESTAMP NOT NULL,        -- Thời gian sự kiện xảy ra
    status VARCHAR(50) NOT NULL,           -- 'normal', 'duplicate', 'triggered'
    reason VARCHAR(255) NOT NULL,          -- Lý do xử lý (đã trigger cảnh báo hay bỏ qua)
    
    -- Thông tin chi tiết cho ACCESS LOG
    student_id VARCHAR(50) NULL,
    gate_id VARCHAR(50) NULL,
    access_action VARCHAR(50) NULL,        -- 'GRANTED' hoặc 'DENIED'
    card_uid VARCHAR(50) NULL,
    class_name VARCHAR(100) NULL,

    -- Thông tin chi tiết cho FIRE ALARM LOG
    device_id VARCHAR(50) NULL,
    location VARCHAR(100) NULL,
    temperature DECIMAL(5, 2) NULL,
    alarm_action VARCHAR(100) NULL,        -- Ví dụ: 'EVACUATION_TRIGGERED'

    received_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

-- -------------------------------------------------------------------------
-- 6. TABLE: idempotency_keys (Chống trùng lặp gửi tin qua API headers)
-- -------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS idempotency_keys (
    idempotency_key VARCHAR(100) PRIMARY KEY,
    response_data JSON NOT NULL,            -- Lưu phản hồi cached dạng JSON để trả về ngay cho client
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

-- -------------------------------------------------------------------------
-- INDEXES FOR PERFORMANCE OPTIMIZATION (Tăng tốc tìm kiếm)
-- -------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_inbound_events_alert_id ON inbound_events(alert_id);
CREATE INDEX IF NOT EXISTS idx_notification_logs_alert_id ON notification_logs(alert_id);
CREATE INDEX IF NOT EXISTS idx_notification_logs_event_id ON notification_logs(event_id);
CREATE INDEX IF NOT EXISTS idx_notification_logs_status ON notification_logs(status);
CREATE INDEX IF NOT EXISTS idx_analytics_signals_type ON analytics_inbound_signals(log_type);
CREATE INDEX IF NOT EXISTS idx_analytics_signals_status ON analytics_inbound_signals(status);

-- -------------------------------------------------------------------------
-- MẪU DỮ LIỆU BAN ĐẦU (SEED DATA FOR CHANNELS CONFIG)
-- -------------------------------------------------------------------------
INSERT INTO channels_config (channel_name, is_mock, config_data) VALUES
('telegram', TRUE, '{"token": "YOUR_TELEGRAM_BOT_TOKEN", "chat_id": "YOUR_TELEGRAM_CHAT_ID"}'),
('discord', TRUE, '{"webhook_url": "YOUR_DISCORD_WEBHOOK_URL"}'),
('email', TRUE, '{"smtp_host": "smtp.gmail.com", "smtp_port": 587, "username": "your_email@gmail.com", "password": "your_app_password"}'),
('sms', TRUE, '{}'),
('zalo', TRUE, '{}')
ON CONFLICT (channel_name) DO NOTHING;
