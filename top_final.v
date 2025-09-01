`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////

// Final Unified Top-Level Module

// Full inference pipeline:

//   FC1 (784->128) -> ReLU -> FC2 (128->10) -> ArgMax

//////////////////////////////////////////////////////////////////////////////////



module top_final #(

    parameter IN_SIZE        = 784,

    parameter HIDDEN_SIZE    = 128,

    parameter OUT_SIZE       = 10,

    parameter PARALLEL_MACS1 = 1,

    parameter PARALLEL_MACS2 = 1,

    parameter DATA_WIDTH     = 16,   // Q15

    parameter WEIGHT_WIDTH   = 16,

    parameter ACC_WIDTH1     = 47,

    parameter ACC_WIDTH2     = 47

)(

    input  wire clk,

    input  wire rst,

    input  wire start,

    output wire done,

    output wire [3:0] predicted_digit

);



    // --- Internal Wires ---

    wire signed [(HIDDEN_SIZE*DATA_WIDTH)-1:0] fc1_out;

    wire signed [(HIDDEN_SIZE*DATA_WIDTH)-1:0] relu_out;

    wire signed [(OUT_SIZE*DATA_WIDTH)-1:0]    fc2_out;

    wire done_fc1;

    wire done_fc2;



    // --- Fully Connected Layer 1 ---

    fullyconnected #(

        .IN_SIZE(IN_SIZE),

        .OUT_SIZE(HIDDEN_SIZE),

        .PARALLEL_MACS(PARALLEL_MACS1),

        .DATA_WIDTH(DATA_WIDTH),

        .ACC_WIDTH(ACC_WIDTH1)

    ) fc1_inst (

        .clk(clk),

        .rst(rst),

        .start(start),

        .done(done_fc1),

        .flattened_output_vec(fc1_out)

    );



    // --- ReLU Activation ---

    relu #(

        .VEC_SIZE(HIDDEN_SIZE),

        .DATA_WIDTH(DATA_WIDTH)

    ) relu_inst (

        .flattened_input_vec(fc1_out),

        .flattened_output_vec(relu_out)

    );



    // --- Fully Connected Layer 2 ---

    fullyconnected_l2 #(

        .IN_SIZE_L2(HIDDEN_SIZE),

        .OUT_SIZE_L2(OUT_SIZE),

        .PARALLEL_MACS_L2(PARALLEL_MACS2),

        .DATA_WIDTH_L2(DATA_WIDTH),

        .WEIGHT_WIDTH_L2(WEIGHT_WIDTH),

        .ACC_WIDTH_L2(ACC_WIDTH2)

    ) fc2_inst (

        .clk(clk),

        .rst(rst),

        .start(done_fc1),      // start when FC1+ReLU done

        .flattened_input_vec(relu_out),  // ? take inputs from ReLU

        .done(done_fc2),

        .flattened_output_vec(fc2_out)

    );



    // --- ArgMax ---

    argmax #(

        .NUM_CLASSES(OUT_SIZE),

        .DATA_WIDTH(DATA_WIDTH)

    ) argmax_inst (

        .in_vec(fc2_out),

        .max_index(predicted_digit)

    );



    // --- Final Done Signal ---

    assign done = done_fc2;



endmodule