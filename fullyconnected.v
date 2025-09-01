`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Fully Connected Layer (FC1)
//
// MODIFICATION:
// - Added pipeline registers to feed the MAC units synchronously from BRAM.
//   This is a critical change for FPGA synthesis.
//////////////////////////////////////////////////////////////////////////////////

module fullyconnected #(
    parameter IN_SIZE       = 784,
    parameter OUT_SIZE      = 128,
    parameter PARALLEL_MACS = 1,
    parameter DATA_WIDTH    = 16,
    parameter ACC_WIDTH     = 47
)(
    input  wire clk,
    input  wire rst,
    input  wire start,
    output reg  done,
    output wire signed [(OUT_SIZE * DATA_WIDTH)-1:0] flattened_output_vec
);

    // --- Internal Memories & Datapath ---
    reg signed [DATA_WIDTH-1:0] input_image [0:IN_SIZE-1];
    reg signed [DATA_WIDTH-1:0] weights     [0:IN_SIZE*OUT_SIZE-1];
    reg signed [DATA_WIDTH-1:0] biases      [0:OUT_SIZE-1];
    reg signed [DATA_WIDTH-1:0] output_vec  [0:OUT_SIZE-1];

    reg signed [(OUT_SIZE * DATA_WIDTH)-1:0] flattened_output_reg;
    reg [9:0] x;
    reg [9:0] i;
    reg [3:0] j;
    reg [9:0] m;
    integer p;

    always @(*) begin
        for (x = 0; x < 128; x = x + 1) begin
            flattened_output_reg[(x+1)*DATA_WIDTH-1 -: DATA_WIDTH] = output_vec[x];
        end
    end
    assign flattened_output_vec = flattened_output_reg;

    localparam S_IDLE = 2'd0, S_LOAD = 2'd1, S_RUN = 2'd2, S_DONE = 2'd3;
    reg [1:0] state, next_state;

    integer out_idx;
    integer in_idx;

    wire signed [ACC_WIDTH-1:0] mac_out   [0:PARALLEL_MACS-1];
    reg  signed [ACC_WIDTH-1:0] mac_accum [0:OUT_SIZE-1];
    reg        mac_en;
    reg  signed [ACC_WIDTH-1:0] parallel_mac_sum;
    wire signed [ACC_WIDTH-1:0] next_mac_accum;

    // ? ADDED: Pipeline registers for synchronous BRAM reads.
    reg signed [DATA_WIDTH-1:0] input_pipe   [0:PARALLEL_MACS-1];
    reg signed [DATA_WIDTH-1:0] weights_pipe [0:PARALLEL_MACS-1];


    // --- Parallel MAC Array ---
    genvar k;
    generate
        for (k=0; k<1; k=k+1) begin: mac_array
            mac mac_inst (
                .en(mac_en),
                // ? MODIFIED: MACs are now fed from the stable pipeline registers.
                .a(input_pipe[k]),
                .b(weights_pipe[k]),
                .acc(mac_out[k])
            );
        end
    endgenerate

    // Load memories
    initial begin
        $readmemh("digit.mem", input_image);
        $readmemh("weights_l1.mem",  weights);
        $readmemh("biases_l1.mem",   biases);
    end

    // FSM state reg
    always @(posedge clk or posedge rst) begin
        if (rst) state <= S_IDLE;
        else     state <= next_state;
    end

    // FSM next state
    always @(*) begin
        case (state)
            S_IDLE  : next_state = start ? S_LOAD : S_IDLE;
            S_LOAD  : next_state = S_RUN;
            S_RUN   : next_state = (out_idx == OUT_SIZE - 1 && in_idx + PARALLEL_MACS >= IN_SIZE) ? S_DONE : S_RUN;
            S_DONE  : next_state = S_IDLE;
            default : next_state = S_IDLE;
        endcase
    end

    // Parallel MAC sum
    always @(*) begin
        parallel_mac_sum = 0;
        for (j = 0; j < 1; j = j + 1) begin
            parallel_mac_sum = parallel_mac_sum + mac_out[j];
        end
    end

    assign next_mac_accum = mac_accum[out_idx] + parallel_mac_sum;

    // FSM outputs
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            done    <= 0;
            out_idx <= 0;
            in_idx  <= 0;
            for (i=0; i<OUT_SIZE; i=i+1) begin
                mac_accum[i] <= 0;
                output_vec[i] <= 0;
            end
        end else begin
            case (state)
                S_IDLE: begin
                    done    <= 0;
                    mac_en  <= 0;
                    for (i=0; i<OUT_SIZE; i=i+1) begin
                        mac_accum[i] <= 0;
                        output_vec[i] <= 0;
                    end
                    out_idx <= 0;
                    in_idx  <= 0;
                    mac_en  <= 1;
                end

                S_LOAD: begin
                    for (m=0; m<128; m=m+1)
                        mac_accum[m] <= ({ {(ACC_WIDTH-DATA_WIDTH){biases[m][DATA_WIDTH-1]}}, biases[m] } <<< 15);
                end

                S_RUN: begin
                    // ? ADDED: On every clock cycle, pre-fetch data for the NEXT cycle.
                    for ( p = 0; p < 1; p = p + 1) begin
                        if (in_idx + p < IN_SIZE) begin
                            input_pipe[p]   <= input_image[in_idx + p];
                            weights_pipe[p] <= weights[(in_idx + p)*OUT_SIZE + out_idx];
                        end else begin
                            input_pipe[p]   <= 0;
                            weights_pipe[p] <= 0;
                        end
                    end

                    // The rest of the logic operates on data fetched in the PREVIOUS cycle.
                    mac_accum[out_idx] <= next_mac_accum;

                    if (in_idx + 1 >= IN_SIZE) begin
                        output_vec[out_idx] <= next_mac_accum >>> 15 ;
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
endmodule

