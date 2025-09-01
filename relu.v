`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// ReLU Layer
// Input  : Q15 activations (16-bit signed)
// Output : Q15 activations (16-bit signed)
// Applies ReLU element-wise: y = max(0, x)
//////////////////////////////////////////////////////////////////////////////////

module relu #(
    parameter VEC_SIZE   = 128, // Corresponds to OUT_SIZE from fullyconnected
    parameter DATA_WIDTH = 16   // Q15 format: signed 16-bit
)(
    input  wire signed [VEC_SIZE*DATA_WIDTH-1:0] flattened_input_vec,
    output wire signed [VEC_SIZE*DATA_WIDTH-1:0] flattened_output_vec
);

    genvar i;
    generate
        for (i = 0; i < VEC_SIZE; i = i + 1) begin: relu_parallel_block
            // Unpack each element
            wire signed [DATA_WIDTH-1:0] input_element;
            assign input_element = flattened_input_vec[(i+1)*DATA_WIDTH-1 -: DATA_WIDTH];

            // ReLU: if negative ? 0, else ? input
            assign flattened_output_vec[(i+1)*DATA_WIDTH-1 -: DATA_WIDTH] =
                   (input_element[DATA_WIDTH-1] == 1'b1) ? {DATA_WIDTH{1'b0}} : input_element;
        end
    endgenerate

endmodule
