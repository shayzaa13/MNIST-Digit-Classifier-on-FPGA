`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Second Fully Connected Layer (FC2) - Modified
// Input : 128 neurons (Q15, flattened bus from ReLU)
// Output: 10 neurons (Q15)
// Notes :
//   - Removes file read for input_vec
//   - Unpacks flattened ReLU outputs into input_vec[]
//   - Biases still loaded from file (can be changed later)
//////////////////////////////////////////////////////////////////////////////////

module fullyconnected_l2 #(
    parameter IN_SIZE_L2       = 128,
    parameter OUT_SIZE_L2      = 10,
    parameter PARALLEL_MACS_L2 = 1,
    parameter DATA_WIDTH_L2    = 16,   // Q15 inputs
    parameter WEIGHT_WIDTH_L2  = 16,   // Q15 weights
    parameter ACC_WIDTH_L2     = 47    // wide accumulator (Q30 + margin)
)(
    input  wire clk,
    input  wire rst,
    input  wire start,

    // ? Direct input from ReLU (flattened bus)
    input  wire signed [(IN_SIZE_L2 * DATA_WIDTH_L2)-1:0] flattened_input_vec,

    output reg  done,
    output reg signed [(OUT_SIZE_L2 * DATA_WIDTH_L2)-1:0] flattened_output_vec
);

    // --- Internal Memories ---
    reg  signed [DATA_WIDTH_L2-1:0]   input_vec [0:IN_SIZE_L2-1];   // unpacked inputs
    reg  signed [WEIGHT_WIDTH_L2-1:0] weights   [0:IN_SIZE_L2*OUT_SIZE_L2-1];
    reg  signed [DATA_WIDTH_L2-1:0]   output_vec[0:OUT_SIZE_L2-1];  // Q15 outputs
    reg  signed [ACC_WIDTH_L2-1:0]    mac_accum [0:OUT_SIZE_L2-1];

    // --- Biases ---
    reg signed [DATA_WIDTH_L2-1:0] biases [0:OUT_SIZE_L2-1];

    // --- State Machine ---
    localparam S_IDLE = 2'd0, S_LOAD = 2'd1, S_RUN = 2'd2, S_DONE = 2'd3;
    reg [1:0] state, next_state;

    // --- Counters ---
    integer out_idx;
    integer in_idx;
    integer j, x, a;

    reg        mac_en;
    wire signed [ACC_WIDTH_L2-1:0] mac_out [0:PARALLEL_MACS_L2-1];
    reg  signed [ACC_WIDTH_L2-1:0] parallel_mac_sum;
    wire signed [ACC_WIDTH_L2-1:0] next_mac_accum;

    // --- Parallel MAC Array ---
    genvar k;
    generate
        for (k=0; k<1; k=k+1) begin: mac_array_l2
            mac_l2 mac_inst (
                .en(mac_en),
                .a((in_idx + k < 128) ? input_vec[in_idx + k] : 0 ),
                .b((in_idx + k < 128) ? weights[(in_idx + k)*OUT_SIZE_L2 + out_idx] : 0),
                .acc(mac_out[k])
            );
        end
    endgenerate

    // --- Load weights & biases only ---
    initial begin
        $readmemh("weights_l2.mem", weights);
        $readmemh("biases_l2.mem",  biases);
    end

    // --- Unpack flattened input from ReLU ---
    always @(*) begin
        for (x = 0; x < 128; x = x + 1) begin
            input_vec[x] = flattened_input_vec[(x+1)*DATA_WIDTH_L2-1 -: DATA_WIDTH_L2];
        end
    end

    // --- State Machine Registers ---
    always @(posedge clk or posedge rst) begin
        if (rst) state <= S_IDLE;
        else     state <= next_state;
    end

    always @(*) begin
        case (state)
            S_IDLE  : next_state = start ? S_LOAD : S_IDLE;
            S_LOAD  : next_state = S_RUN;
            S_RUN   : next_state = (out_idx == OUT_SIZE_L2 - 1 && in_idx + PARALLEL_MACS_L2 >= IN_SIZE_L2) ? S_DONE : S_RUN;
            S_DONE  : next_state = S_IDLE;
            default : next_state = S_IDLE;
        endcase
    end

    // --- MAC Sum ---
    always @(*) begin
        parallel_mac_sum = 0;
        for (j = 0; j < 1; j = j + 1) begin
            parallel_mac_sum = parallel_mac_sum + mac_out[j];
        end
    end

    assign next_mac_accum = mac_accum[out_idx] + parallel_mac_sum;

    // --- FSM Actions ---
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            done    <= 0;
            out_idx <= 0;
            in_idx  <= 0;
            for (a=0; a<10; a=a+1) begin
                mac_accum[a]  <= 0;
                output_vec[a] <= 0;
            end
        end else begin
            case (state)
                S_IDLE: begin
                    done   <= 0;
                    mac_en <= 0;
                    for (a=0; a<10; a=a+1) begin
                        mac_accum[a]  <= 0;
                        output_vec[a] <= 0;
                    end
                    out_idx <= 0;
                    in_idx  <= 0;
                    mac_en  <= 1;
                end

                S_LOAD: begin
                    for (a=0; a<10; a=a+1)
                        mac_accum[a] <= ({ {(ACC_WIDTH_L2-DATA_WIDTH_L2){biases[a][DATA_WIDTH_L2-1]}}, biases[a] } <<< 15);
                end

                S_RUN: begin
                    mac_accum[out_idx] <= next_mac_accum;
                    if (in_idx + 1 >= 128) begin
                        output_vec[out_idx] <= (next_mac_accum >>> 15);
                        out_idx <= out_idx + 1;
                        in_idx  <= 0;
                    end else begin
                        in_idx <= in_idx + 1;
                    end
                end

                S_DONE: begin
                    done <= 1;
                end
            endcase
        end
    end

    // --- Pack Q15 outputs into flattened bus ---
    always @(*) begin
        for (x = 0; x < 10; x = x + 1) begin
            flattened_output_vec[(x+1)*DATA_WIDTH_L2-1 -: DATA_WIDTH_L2] = output_vec[x];
        end
    end

endmodule
