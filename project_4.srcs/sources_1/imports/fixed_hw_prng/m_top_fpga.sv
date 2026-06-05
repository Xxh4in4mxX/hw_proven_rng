module m_top_fpga (
    input  logic clk,           // Chan thach anh 100MHz (W5)
    input  logic btnC,          // Nut nhan giua lam chan Reset cung
    input  logic sw0,           // Cong tac bat/tat che do sinh va truyen phat
    output logic RsTx           // Chan truyen phat du lieu UART (A18)
);
    // Dong bo hoa chan Reset muc thap cho loi he thong
    wire w_rst_n = ~btnC;
    
    // 75MHz wire
    wire w_clk_75MHz;
    clk_wiz_0 clock_divider (
        .clk_in1(clk),
        .clk_out1(w_clk_75MHz)
    );

    // Cac duong day lien ket trung gian
    wire [127:0] w_rnd_state;
    logic        w_en_RND;
    
    logic        tx_start;
    logic [7:0]  tx_data;
    wire         tx_done;

    // 1. Khoi tao loi sinh so ngau nhien song song 128-bit da toi uu
    m_top_parallel prng_core (
        .w_clk        (w_clk_75MHz),
        .w_rst_n      (w_rst_n),
        .w_en_RND     (w_en_RND),
        .w_rnd_state  (w_rnd_state)
    );

    // 2. Khoi tao module truyen UART
    uart_tx serial_transmitter (
        .clk      (w_clk_75MHz),
        .rst_n    (w_rst_n),
        .tx_start (tx_start),
        .tx_data  (tx_data),
        .tx_line  (RsTx),
        .tx_done  (tx_done),
        .tx_busy  ()
    );

    // 3. Khoi FSM dieu khien tuan tu hoa luong du lieu 128-bit
    enum logic [2:0] {S_IDLE, S_GEN_PULSE, S_WAIT_PIPE, S_SEND_BYTE, S_WAIT_BYTE} fsm_state;
    logic [3:0]   byte_cnt;
    logic [127:0] r_tx_buffer;

    always_ff @(posedge w_clk_75MHz or negedge w_rst_n) begin
        if (!w_rst_n) begin
            fsm_state   <= S_IDLE;
            w_en_RND    <= 1'b0;
            tx_start    <= 1'b0;
            tx_data     <= 8'b0;
            byte_cnt    <= 0;
            r_tx_buffer <= 128'b0;
        end else begin
            case (fsm_state)
                S_IDLE: begin
                    tx_start <= 1'b0;
                    if (sw0) begin
                        w_en_RND  <= 1'b1; // Phat xung kich hoat loi PRNG
                        fsm_state <= S_GEN_PULSE;
                    end
                end

                S_GEN_PULSE: begin
                    w_en_RND    <= 1'b0;         // Ngat xung kich hoat ngay chu ky sau
                    fsm_state   <= S_WAIT_PIPE;
                end
                
                S_WAIT_PIPE: begin
                    r_tx_buffer <= w_rnd_state;
                    byte_cnt    <= 0;
                    fsm_state   <= S_SEND_BYTE;
                end

                S_SEND_BYTE: begin
                    tx_data   <= r_tx_buffer[127:120];
                    tx_start  <= 1'b1;
                    fsm_state <= S_WAIT_BYTE;
                end

                S_WAIT_BYTE: begin
                    tx_start <= 1'b0;
                    if (tx_done) begin
                        r_tx_buffer <= {r_tx_buffer[119:0], 8'b0};
                        
                        if (byte_cnt == 4'd15) begin
                            fsm_state <= S_IDLE; 
                        end else begin
                            byte_cnt  <= byte_cnt + 1;
                            fsm_state <= S_SEND_BYTE;
                        end
                    end
                end
                default: fsm_state <= S_IDLE;
            endcase
        end
    end
endmodule