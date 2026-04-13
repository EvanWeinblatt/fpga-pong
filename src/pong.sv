module top (
    input  logic        CLOCK_50,
    input  logic [1:0]  KEY,
    input  logic [9:0]  SW,
    output logic [3:0]  VGA_R,
    output logic [3:0]  VGA_G,
    output logic [3:0]  VGA_B,
    output logic        VGA_HS,
    output logic        VGA_VS
);
    pong_top game (
        .CLOCK_50(CLOCK_50),
        .KEY(KEY),
        .SW(SW),
        .VGA_R(VGA_R),
        .VGA_G(VGA_G),
        .VGA_B(VGA_B),
        .VGA_HS(VGA_HS),
        .VGA_VS(VGA_VS)
    );
endmodule

module pong_top (
    input  logic        CLOCK_50,
    input  logic [1:0]  KEY,
    input  logic [9:0]  SW,
    output logic [3:0]  VGA_R,
    output logic [3:0]  VGA_G,
    output logic [3:0]  VGA_B,
    output logic        VGA_HS,
    output logic        VGA_VS
);
    localparam int H_VISIBLE = 640;
    localparam int V_VISIBLE = 480;
    localparam int BALL_SIZE = 10;
    localparam int BALL_SPEED = 4;
    localparam int PADDLE_LENGTH = 96;
    localparam int PADDLE_THICKNESS = 12;
    localparam int PADDLE_SPEED = 6;
    localparam int P1_X = 24;
    localparam int P2_X = H_VISIBLE - P1_X - PADDLE_THICKNESS;
    localparam int WIN_SCORE = 10;

    typedef enum logic [1:0] {
        SCREEN_START,
        SCREEN_PLAY,
        SCREEN_GAME_OVER
    } screen_t;

    logic pixel_tick;
    logic [9:0] pixel_x;
    logic [9:0] pixel_y;
    logic active_video;
    logic new_frame;
    logic reset_down;
    logic start_down;
    logic [1:0] key_meta;
    logic [1:0] key_sync;

    screen_t screen;
    screen_t screen_next;
    logic [9:0] p1_y;
    logic [9:0] p2_y;
    logic [9:0] p1_y_next;
    logic [9:0] p2_y_next;
    logic signed [10:0] ball_x;
    logic signed [10:0] ball_y;
    logic signed [10:0] ball_x_next;
    logic signed [10:0] ball_y_next;
    logic signed [4:0] ball_dx;
    logic signed [4:0] ball_dy;
    logic signed [4:0] ball_dx_next;
    logic signed [4:0] ball_dy_next;
    logic [3:0] p1_score;
    logic [3:0] p2_score;
    logic [3:0] p1_score_next;
    logic [3:0] p2_score_next;
    logic [1:0] winner;
    logic [1:0] winner_next;
    logic signed [11:0] bx;
    logic signed [11:0] by;
    logic signed [5:0] bdx;
    logic signed [5:0] bdy;
    logic scored;

    always_ff @(posedge CLOCK_50) begin
        key_meta <= ~KEY;
        key_sync <= key_meta;
    end

    assign reset_down = key_sync[0];
    assign start_down = key_sync[1];

    always_ff @(posedge CLOCK_50) begin
        if (reset_down) begin
            pixel_tick <= 1'b0;
        end else begin
            pixel_tick <= ~pixel_tick;
        end
    end

    vga_timing timing (
        .clk(CLOCK_50),
        .reset(reset_down),
        .pixel_tick(pixel_tick),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .active_video(active_video),
        .new_frame(new_frame),
        .hsync(VGA_HS),
        .vsync(VGA_VS)
    );

    always_comb begin
        screen_next = screen;
        p1_y_next = p1_y;
        p2_y_next = p2_y;
        ball_x_next = ball_x;
        ball_y_next = ball_y;
        ball_dx_next = ball_dx;
        ball_dy_next = ball_dy;
        p1_score_next = p1_score;
        p2_score_next = p2_score;
        winner_next = winner;

        bx = ball_x + ball_dx;
        by = ball_y + ball_dy;
        bdx = ball_dx;
        bdy = ball_dy;
        scored = 1'b0;

        if (screen == SCREEN_START) begin
            if (start_down) begin
                screen_next = SCREEN_PLAY;
                p1_y_next = (V_VISIBLE - PADDLE_LENGTH) / 2;
                p2_y_next = (V_VISIBLE - PADDLE_LENGTH) / 2;
                ball_x_next = (H_VISIBLE - BALL_SIZE) / 2;
                ball_y_next = (V_VISIBLE - BALL_SIZE) / 2;
                ball_dx_next = BALL_SPEED;
                ball_dy_next = BALL_SPEED / 2;
                p1_score_next = 4'd0;
                p2_score_next = 4'd0;
                winner_next = 2'd0;
            end
        end else if (screen == SCREEN_PLAY) begin
            if (!SW[5]) begin
                p1_y_next = move_paddle(p1_y, SW[1], SW[2]);
                p2_y_next = move_paddle(p2_y, SW[8], SW[9]);

                if (by <= 0) begin
                    by = 0;
                    bdy = -ball_dy;
                end else if (by >= V_VISIBLE - BALL_SIZE) begin
                    by = V_VISIBLE - BALL_SIZE;
                    bdy = -ball_dy;
                end

                if ((ball_dx < 0) && (ball_x >= P1_X + PADDLE_THICKNESS) && (bx <= P1_X + PADDLE_THICKNESS) &&
                    ((by + BALL_SIZE) >= p1_y_next) && (by <= (p1_y_next + PADDLE_LENGTH))) begin
                    bx = P1_X + PADDLE_THICKNESS;
                    bdx = BALL_SPEED;
                    bdy = paddle_angle(by + (BALL_SIZE / 2), p1_y_next);
                end else if ((ball_dx < 0) && (bx <= 0)) begin
                    scored = 1'b1;
                    p2_score_next = p2_score + 4'd1;
                    ball_x_next = (H_VISIBLE - BALL_SIZE) / 2;
                    ball_y_next = (V_VISIBLE - BALL_SIZE) / 2;
                    ball_dx_next = BALL_SPEED;
                    ball_dy_next = bdy[4:0];
                    if ((p2_score + 4'd1) >= WIN_SCORE) begin
                        screen_next = SCREEN_GAME_OVER;
                        winner_next = 2'd2;
                    end
                end else if ((ball_dx > 0) && ((ball_x + BALL_SIZE) <= P2_X) && ((bx + BALL_SIZE) >= P2_X) &&
                             ((by + BALL_SIZE) >= p2_y_next) && (by <= (p2_y_next + PADDLE_LENGTH))) begin
                    bx = P2_X - BALL_SIZE;
                    bdx = -BALL_SPEED;
                    bdy = paddle_angle(by + (BALL_SIZE / 2), p2_y_next);
                end else if ((ball_dx > 0) && (bx >= H_VISIBLE - BALL_SIZE)) begin
                    scored = 1'b1;
                    p1_score_next = p1_score + 4'd1;
                    ball_x_next = (H_VISIBLE - BALL_SIZE) / 2;
                    ball_y_next = (V_VISIBLE - BALL_SIZE) / 2;
                    ball_dx_next = -BALL_SPEED;
                    ball_dy_next = bdy[4:0];
                    if ((p1_score + 4'd1) >= WIN_SCORE) begin
                        screen_next = SCREEN_GAME_OVER;
                        winner_next = 2'd1;
                    end
                end

                if (!scored) begin
                    ball_x_next = bx[10:0];
                    ball_y_next = by[10:0];
                    ball_dx_next = bdx[4:0];
                    ball_dy_next = bdy[4:0];
                end
            end
        end
    end

    always_ff @(posedge CLOCK_50) begin
        if (reset_down) begin
            screen <= SCREEN_START;
            p1_y <= (V_VISIBLE - PADDLE_LENGTH) / 2;
            p2_y <= (V_VISIBLE - PADDLE_LENGTH) / 2;
            ball_x <= (H_VISIBLE - BALL_SIZE) / 2;
            ball_y <= (V_VISIBLE - BALL_SIZE) / 2;
            ball_dx <= BALL_SPEED;
            ball_dy <= BALL_SPEED / 2;
            p1_score <= 4'd0;
            p2_score <= 4'd0;
            winner <= 2'd0;
        end else if (new_frame) begin
            screen <= screen_next;
            p1_y <= p1_y_next;
            p2_y <= p2_y_next;
            ball_x <= ball_x_next;
            ball_y <= ball_y_next;
            ball_dx <= ball_dx_next;
            ball_dy <= ball_dy_next;
            p1_score <= p1_score_next;
            p2_score <= p2_score_next;
            winner <= winner_next;
        end
    end

    pong_renderer renderer (
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .active_video(active_video),
        .screen(screen),
        .p1_y(p1_y),
        .p2_y(p2_y),
        .ball_x(ball_x[9:0]),
        .ball_y(ball_y[9:0]),
        .p1_score(p1_score),
        .p2_score(p2_score),
        .winner(winner),
        .red(VGA_R),
        .green(VGA_G),
        .blue(VGA_B)
    );

    function automatic [9:0] move_paddle(input [9:0] y, input logic up, input logic down);
        if (up && !down) begin
            if (y <= PADDLE_SPEED) begin
                move_paddle = 10'd0;
            end else begin
                move_paddle = y - PADDLE_SPEED;
            end
        end else if (down && !up) begin
            if (y >= V_VISIBLE - PADDLE_LENGTH - PADDLE_SPEED) begin
                move_paddle = V_VISIBLE - PADDLE_LENGTH;
            end else begin
                move_paddle = y + PADDLE_SPEED;
            end
        end else begin
            move_paddle = y;
        end
    endfunction

    function automatic signed [4:0] paddle_angle(input signed [11:0] ball_center, input [9:0] paddle_y);
        if (ball_center < paddle_y + (PADDLE_LENGTH / 3)) begin
            paddle_angle = -BALL_SPEED;
        end else if (ball_center > paddle_y + ((2 * PADDLE_LENGTH) / 3)) begin
            paddle_angle = BALL_SPEED;
        end else if (ball_center < paddle_y + (PADDLE_LENGTH / 2)) begin
            paddle_angle = -(BALL_SPEED / 2);
        end else begin
            paddle_angle = BALL_SPEED / 2;
        end
    endfunction
endmodule

module vga_timing (
    input  logic       clk,
    input  logic       reset,
    input  logic       pixel_tick,
    output logic [9:0] pixel_x,
    output logic [9:0] pixel_y,
    output logic       active_video,
    output logic       new_frame,
    output logic       hsync,
    output logic       vsync
);
    localparam int H_VISIBLE = 640;
    localparam int H_FRONT = 16;
    localparam int H_SYNC = 96;
    localparam int H_BACK = 48;
    localparam int H_TOTAL = H_VISIBLE + H_FRONT + H_SYNC + H_BACK;
    localparam int V_VISIBLE = 480;
    localparam int V_FRONT = 10;
    localparam int V_SYNC = 2;
    localparam int V_BACK = 33;
    localparam int V_TOTAL = V_VISIBLE + V_FRONT + V_SYNC + V_BACK;

    always_ff @(posedge clk) begin
        if (reset) begin
            pixel_x <= 10'd0;
            pixel_y <= 10'd0;
        end else if (pixel_tick) begin
            if (pixel_x == H_TOTAL - 1) begin
                pixel_x <= 10'd0;
                if (pixel_y == V_TOTAL - 1) begin
                    pixel_y <= 10'd0;
                end else begin
                    pixel_y <= pixel_y + 10'd1;
                end
            end else begin
                pixel_x <= pixel_x + 10'd1;
            end
        end
    end

    assign active_video = (pixel_x < H_VISIBLE) && (pixel_y < V_VISIBLE);
    assign hsync = ~((pixel_x >= H_VISIBLE + H_FRONT) && (pixel_x < H_VISIBLE + H_FRONT + H_SYNC));
    assign vsync = ~((pixel_y >= V_VISIBLE + V_FRONT) && (pixel_y < V_VISIBLE + V_FRONT + V_SYNC));
    assign new_frame = pixel_tick && (pixel_x == 10'd0) && (pixel_y == 10'd0);
endmodule

module pong_renderer (
    input  logic [9:0] pixel_x,
    input  logic [9:0] pixel_y,
    input  logic       active_video,
    input  logic [1:0] screen,
    input  logic [9:0] p1_y,
    input  logic [9:0] p2_y,
    input  logic [9:0] ball_x,
    input  logic [9:0] ball_y,
    input  logic [3:0] p1_score,
    input  logic [3:0] p2_score,
    input  logic [1:0] winner,
    output logic [3:0] red,
    output logic [3:0] green,
    output logic [3:0] blue
);
    localparam int BALL_SIZE = 10;
    localparam int H_VISIBLE = 640;
    localparam int PADDLE_LENGTH = 96;
    localparam int PADDLE_THICKNESS = 12;
    localparam int P1_X = 24;
    localparam int P2_X = H_VISIBLE - P1_X - PADDLE_THICKNESS;

    logic ball_on;
    logic p1_on;
    logic p2_on;
    logic center_line_on;
    logic start_title_on;
    logic start_hint_on;
    logic over_title_on;
    logic over_winner_on;
    logic over_hint_on;
    logic p1_score_on;
    logic p2_score_on;

    always_comb begin
        ball_on = active_video &&
                  (pixel_x >= ball_x) && (pixel_x < ball_x + BALL_SIZE) &&
                  (pixel_y >= ball_y) && (pixel_y < ball_y + BALL_SIZE);
        p1_on = active_video &&
                (pixel_x >= P1_X) && (pixel_x < P1_X + PADDLE_THICKNESS) &&
                (pixel_y >= p1_y) && (pixel_y < p1_y + PADDLE_LENGTH);
        p2_on = active_video &&
                (pixel_x >= P2_X) && (pixel_x < P2_X + PADDLE_THICKNESS) &&
                (pixel_y >= p2_y) && (pixel_y < p2_y + PADDLE_LENGTH);
        center_line_on = active_video &&
                         (pixel_x >= 318) && (pixel_x < 322) &&
                         (((pixel_y / 24) % 2) == 0);
        start_title_on = text_pixel(pixel_x, pixel_y, 224, 96, 3, 4, 0, p1_score, p2_score, winner);
        start_hint_on = text_pixel(pixel_x, pixel_y, 224, 224, 2, 8, 1, p1_score, p2_score, winner);
        over_title_on = text_pixel(pixel_x, pixel_y, 104, 104, 3, 9, 2, p1_score, p2_score, winner);
        over_winner_on = text_pixel(pixel_x, pixel_y, 164, 224, 2, 13, 3, p1_score, p2_score, winner);
        over_hint_on = text_pixel(pixel_x, pixel_y, 224, 336, 2, 8, 6, p1_score, p2_score, winner);
        p1_score_on = text_pixel(pixel_x, pixel_y, 200, 64, 2, 5, 4, p1_score, p2_score, winner);
        p2_score_on = text_pixel(pixel_x, pixel_y, 392, 64, 2, 5, 5, p1_score, p2_score, winner);

        red = 4'h0;
        green = 4'h0;
        blue = 4'h0;

        if (active_video) begin
            case (screen)
                2'd0: begin
                    blue = 4'h2;
                    if (start_title_on || start_hint_on) begin
                        red = 4'hF;
                        green = 4'hF;
                        blue = 4'hF;
                    end
                end
                2'd1: begin
                    if (center_line_on) begin
                        red = 4'h3;
                        green = 4'h3;
                        blue = 4'h3;
                    end
                    if (p1_score_on || p2_score_on) begin
                        red = 4'hF;
                        green = 4'hF;
                        blue = 4'hF;
                    end
                    if (p2_on) begin
                        red = 4'h1;
                        green = 4'hB;
                        blue = 4'hF;
                    end
                    if (p1_on) begin
                        red = 4'h4;
                        green = 4'hF;
                        blue = 4'h6;
                    end
                    if (ball_on) begin
                        red = 4'hF;
                        green = 4'hF;
                        blue = 4'hF;
                    end
                end
                default: begin
                    red = 4'h2;
                    if (over_title_on || over_winner_on || over_hint_on) begin
                        red = 4'hF;
                        green = 4'hF;
                        blue = 4'hF;
                    end
                end
            endcase
        end
    end

    function automatic logic text_pixel(
        input [9:0] px,
        input [9:0] py,
        input int origin_x,
        input int origin_y,
        input int scale_shift,
        input int text_len,
        input int text_id,
        input [3:0] p1,
        input [3:0] p2,
        input [1:0] win
    );
        int local_x;
        int local_y;
        int cell_x;
        int cell_y;
        int char_index;
        int glyph_col;
        logic [7:0] ch;
        logic [4:0] row_bits;
        begin
            text_pixel = 1'b0;
            if ((px >= origin_x) && (py >= origin_y)) begin
                local_x = px - origin_x;
                local_y = py - origin_y;
                cell_x = local_x >> scale_shift;
                cell_y = local_y >> scale_shift;
                char_index = cell_x / 6;
                glyph_col = cell_x % 6;
                if ((char_index < text_len) && (cell_y < 7) && (glyph_col < 5)) begin
                    ch = string_char(text_id, char_index, p1, p2, win);
                    row_bits = glyph_row(ch, cell_y[2:0]);
                    text_pixel = row_bits[4 - glyph_col];
                end
            end
        end
    endfunction

    function automatic logic [7:0] string_char(
        input int text_id,
        input int index,
        input [3:0] p1,
        input [3:0] p2,
        input [1:0] win
    );
        logic [3:0] score;
        begin
            string_char = 8'h20;
            score = (text_id == 5) ? p2 : p1;
            case (text_id)
                0: begin
                    case (index)
                        0: string_char = 8'h50;
                        1: string_char = 8'h4F;
                        2: string_char = 8'h4E;
                        3: string_char = 8'h47;
                        default: string_char = 8'h20;
                    endcase
                end
                1, 6: begin
                    case (index)
                        0: string_char = 8'h50;
                        1: string_char = 8'h52;
                        2: string_char = 8'h45;
                        3: string_char = 8'h53;
                        4: string_char = 8'h53;
                        5: string_char = 8'h20;
                        6: string_char = 8'h42;
                        7: string_char = (text_id == 6) ? 8'h32 : 8'h31;
                        default: string_char = 8'h20;
                    endcase
                end
                2: begin
                    case (index)
                        0: string_char = 8'h47;
                        1: string_char = 8'h41;
                        2: string_char = 8'h4D;
                        3: string_char = 8'h45;
                        4: string_char = 8'h20;
                        5: string_char = 8'h4F;
                        6: string_char = 8'h56;
                        7: string_char = 8'h45;
                        8: string_char = 8'h52;
                        default: string_char = 8'h20;
                    endcase
                end
                3: begin
                    case (index)
                        0: string_char = 8'h50;
                        1: string_char = 8'h4C;
                        2: string_char = 8'h41;
                        3: string_char = 8'h59;
                        4: string_char = 8'h45;
                        5: string_char = 8'h52;
                        6: string_char = 8'h20;
                        7: string_char = (win == 2'd2) ? 8'h32 : 8'h31;
                        8: string_char = 8'h20;
                        9: string_char = 8'h57;
                        10: string_char = 8'h49;
                        11: string_char = 8'h4E;
                        12: string_char = 8'h53;
                        default: string_char = 8'h20;
                    endcase
                end
                4, 5: begin
                    case (index)
                        0: string_char = 8'h50;
                        1: string_char = (text_id == 5) ? 8'h32 : 8'h31;
                        2: string_char = 8'h20;
                        3: string_char = (score >= 4'd10) ? 8'h31 : 8'h20;
                        4: string_char = digit_char((score >= 4'd10) ? 4'd0 : score);
                        default: string_char = 8'h20;
                    endcase
                end
                default: string_char = 8'h20;
            endcase
        end
    endfunction

    function automatic logic [7:0] digit_char(input [3:0] value);
        digit_char = 8'h30 + value;
    endfunction

    function automatic logic [4:0] glyph_row(input logic [7:0] ch, input logic [2:0] row);
        begin
            glyph_row = 5'b00000;
            case (ch)
                8'h20: glyph_row = 5'b00000;
                8'h30: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10011;
                    3: glyph_row = 5'b10101;
                    4: glyph_row = 5'b11001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b01110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h31: case (row)
                    0: glyph_row = 5'b00100;
                    1: glyph_row = 5'b01100;
                    2: glyph_row = 5'b00100;
                    3: glyph_row = 5'b00100;
                    4: glyph_row = 5'b00100;
                    5: glyph_row = 5'b00100;
                    6: glyph_row = 5'b01110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h32: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b00001;
                    3: glyph_row = 5'b00110;
                    4: glyph_row = 5'b01000;
                    5: glyph_row = 5'b10000;
                    6: glyph_row = 5'b11111;
                    default: glyph_row = 5'b00000;
                endcase
                8'h33: case (row)
                    0: glyph_row = 5'b11110;
                    1: glyph_row = 5'b00001;
                    2: glyph_row = 5'b00001;
                    3: glyph_row = 5'b01110;
                    4: glyph_row = 5'b00001;
                    5: glyph_row = 5'b00001;
                    6: glyph_row = 5'b11110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h34: case (row)
                    0: glyph_row = 5'b10010;
                    1: glyph_row = 5'b10010;
                    2: glyph_row = 5'b10010;
                    3: glyph_row = 5'b11111;
                    4: glyph_row = 5'b00010;
                    5: glyph_row = 5'b00010;
                    6: glyph_row = 5'b00010;
                    default: glyph_row = 5'b00000;
                endcase
                8'h35: case (row)
                    0: glyph_row = 5'b11111;
                    1: glyph_row = 5'b10000;
                    2: glyph_row = 5'b10000;
                    3: glyph_row = 5'b11110;
                    4: glyph_row = 5'b00001;
                    5: glyph_row = 5'b00001;
                    6: glyph_row = 5'b11110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h36: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b10000;
                    2: glyph_row = 5'b10000;
                    3: glyph_row = 5'b11110;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b01110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h37: case (row)
                    0: glyph_row = 5'b11111;
                    1: glyph_row = 5'b00001;
                    2: glyph_row = 5'b00010;
                    3: glyph_row = 5'b00100;
                    4: glyph_row = 5'b01000;
                    5: glyph_row = 5'b01000;
                    6: glyph_row = 5'b01000;
                    default: glyph_row = 5'b00000;
                endcase
                8'h38: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b01110;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b01110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h39: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b01111;
                    4: glyph_row = 5'b00001;
                    5: glyph_row = 5'b00001;
                    6: glyph_row = 5'b01110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h41: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b11111;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b10001;
                    default: glyph_row = 5'b00000;
                endcase
                8'h42: case (row)
                    0: glyph_row = 5'b11110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b11110;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b11110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h45: case (row)
                    0: glyph_row = 5'b11111;
                    1: glyph_row = 5'b10000;
                    2: glyph_row = 5'b10000;
                    3: glyph_row = 5'b11110;
                    4: glyph_row = 5'b10000;
                    5: glyph_row = 5'b10000;
                    6: glyph_row = 5'b11111;
                    default: glyph_row = 5'b00000;
                endcase
                8'h47: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10000;
                    3: glyph_row = 5'b10111;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b01110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h49: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b00100;
                    2: glyph_row = 5'b00100;
                    3: glyph_row = 5'b00100;
                    4: glyph_row = 5'b00100;
                    5: glyph_row = 5'b00100;
                    6: glyph_row = 5'b01110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h4C: case (row)
                    0: glyph_row = 5'b10000;
                    1: glyph_row = 5'b10000;
                    2: glyph_row = 5'b10000;
                    3: glyph_row = 5'b10000;
                    4: glyph_row = 5'b10000;
                    5: glyph_row = 5'b10000;
                    6: glyph_row = 5'b11111;
                    default: glyph_row = 5'b00000;
                endcase
                8'h4D: case (row)
                    0: glyph_row = 5'b10001;
                    1: glyph_row = 5'b11011;
                    2: glyph_row = 5'b10101;
                    3: glyph_row = 5'b10101;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b10001;
                    default: glyph_row = 5'b00000;
                endcase
                8'h4E: case (row)
                    0: glyph_row = 5'b10001;
                    1: glyph_row = 5'b11001;
                    2: glyph_row = 5'b10101;
                    3: glyph_row = 5'b10011;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b10001;
                    default: glyph_row = 5'b00000;
                endcase
                8'h4F: case (row)
                    0: glyph_row = 5'b01110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b10001;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b10001;
                    6: glyph_row = 5'b01110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h50: case (row)
                    0: glyph_row = 5'b11110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b11110;
                    4: glyph_row = 5'b10000;
                    5: glyph_row = 5'b10000;
                    6: glyph_row = 5'b10000;
                    default: glyph_row = 5'b00000;
                endcase
                8'h52: case (row)
                    0: glyph_row = 5'b11110;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b11110;
                    4: glyph_row = 5'b10100;
                    5: glyph_row = 5'b10010;
                    6: glyph_row = 5'b10001;
                    default: glyph_row = 5'b00000;
                endcase
                8'h53: case (row)
                    0: glyph_row = 5'b01111;
                    1: glyph_row = 5'b10000;
                    2: glyph_row = 5'b10000;
                    3: glyph_row = 5'b01110;
                    4: glyph_row = 5'b00001;
                    5: glyph_row = 5'b00001;
                    6: glyph_row = 5'b11110;
                    default: glyph_row = 5'b00000;
                endcase
                8'h56: case (row)
                    0: glyph_row = 5'b10001;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b10001;
                    4: glyph_row = 5'b10001;
                    5: glyph_row = 5'b01010;
                    6: glyph_row = 5'b00100;
                    default: glyph_row = 5'b00000;
                endcase
                8'h57: case (row)
                    0: glyph_row = 5'b10001;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b10001;
                    3: glyph_row = 5'b10101;
                    4: glyph_row = 5'b10101;
                    5: glyph_row = 5'b10101;
                    6: glyph_row = 5'b01010;
                    default: glyph_row = 5'b00000;
                endcase
                8'h59: case (row)
                    0: glyph_row = 5'b10001;
                    1: glyph_row = 5'b10001;
                    2: glyph_row = 5'b01010;
                    3: glyph_row = 5'b00100;
                    4: glyph_row = 5'b00100;
                    5: glyph_row = 5'b00100;
                    6: glyph_row = 5'b00100;
                    default: glyph_row = 5'b00000;
                endcase
                default: glyph_row = 5'b00000;
            endcase
        end
    endfunction
endmodule
