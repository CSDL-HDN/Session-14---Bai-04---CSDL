USE rikkeiclinicdb;

DELIMITER //

CREATE PROCEDURE OneTouchPayment(
    IN p_patient_id INT,
    IN p_amount DECIMAL(18,2),
    OUT p_message VARCHAR(255)
)
BEGIN
    DECLARE v_balance DECIMAL(18,2);
    DECLARE v_wallet_status VARCHAR(20);
    
    -- Bẫy lỗi hệ thống bất ngờ (Mất kết nối, sập nguồn giữa chừng)
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET p_message = 'Lỗi: Hệ thống gặp sự cố bất ngờ. Đã hủy bỏ giao dịch hoàn toàn.';
        ROLLBACK;
    END;

    -- MỐC KHỞI TẠO GIAO DỊCH
    START TRANSACTION;

    -- Kiểm tra điều kiện đầu vào: Số tiền thanh toán phải lớn hơn 0
    IF p_amount <= 0 THEN
        SET p_message = 'Lỗi: Số tiền thanh toán phải lớn hơn 0.';
        ROLLBACK;
    ELSE
        -- Lấy số dư và trạng thái ví của bệnh nhân
        SELECT balance, status INTO v_balance, v_wallet_status
        FROM Wallets
        WHERE patient_id = p_patient_id;

        -- Kiểm tra sự tồn tại và trạng thái hoạt động của ví
        IF v_balance IS NULL THEN
            SET p_message = 'Lỗi: Không tìm thấy tài khoản ví của bệnh nhân này.';
            ROLLBACK;
        ELSEIF v_wallet_status <> 'Active' THEN
            SET p_message = 'Lỗi: Ví điện tử của bệnh nhân hiện đang bị khóa.';
            ROLLBACK;
        -- Tình huống 2: Chặn lỗi số dư ví không đủ để tránh âm tiền
        ELSEIF v_balance < p_amount THEN
            SET p_message = 'Lỗi: Số dư ví không đủ để thực hiện thanh toán.';
            ROLLBACK;
        ELSE
            -- thao tác đồng bộ khi dữ liệu đã hoàn toàn hợp lệ
            
            -- Trừ tiền trong Ví
            UPDATE Wallets
            SET balance = balance - p_amount
            WHERE patient_id = p_patient_id;

            --  Giảm trừ khoản nợ tương ứng trong bảng Công nợ
            UPDATE Patient_Invoices
            SET total_due = total_due - p_amount,
                last_updated = NOW()
            WHERE patient_id = p_patient_id;

            -- MỐC XÁC NHẬN GIAO DỊCH THÀNH CÔNG
            SET p_message = 'Thanh toán thành công';
            COMMIT;
        END IF;
    END IF;
END //

DELIMITER ;

CALL OneTouchPayment(1, 200000.00, @msg1);
SELECT @msg1 AS 'Kết quả 1';

-- Xác minh dữ liệu: Ví còn 300,000; nợ giảm xuống còn 1,300,000
SELECT * FROM Wallets WHERE patient_id = 1;
SELECT * FROM Patient_Invoices WHERE patient_id = 1;

CALL OneTouchPayment(2, 200000.00, @msg2);
SELECT @msg2 AS 'Kết quả 2';

-- Xác minh dữ liệu: Số dư ví vẫn giữ nguyên là 50,000 (Không bị âm tiền)
SELECT * FROM Wallets WHERE patient_id = 2;

CALL OneTouchPayment(1, -50000.00, @msg3);
SELECT @msg3 AS 'Kết quả 3';

-- Xác minh dữ liệu: Giao dịch bị hủy ngay lập tức, tiền trong ví không thay đổi
SELECT * FROM Wallets WHERE patient_id = 1;