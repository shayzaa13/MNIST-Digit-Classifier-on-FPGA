`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// ArgMax Module (Modified for Q15 Inputs)
//
// - Takes a flattened vector of scores as input (Q15, 16-bit signed).
// - On 'start', finds the index of the maximum score.
// - Outputs the predicted digit (0-9).
// - Asserts 'done' for one cycle when result is valid.
//////////////////////////////////////////////////////////////////////////////////

//////////////////////////////////////////////////////////////////////////////////
// Argmax Module
// Input : Flattened output vector (10 signed Q15 values from FC2)
// Output: Index of maximum value (0-9, 4-bit unsigned)
// Notes : Comparison is signed.
//////////////////////////////////////////////////////////////////////////////////

module argmax #(
    parameter NUM_CLASSES  = 10,
    parameter DATA_WIDTH   = 16
)(
    input  wire signed [NUM_CLASSES*DATA_WIDTH-1:0] in_vec,  // packed input values
    output reg  [3:0] max_index                        // index of max value
);

    // Unpack into array form
    reg signed [DATA_WIDTH-1:0] values [0:NUM_CLASSES-1];
    integer i;
    reg signed [DATA_WIDTH-1:0] max_val;


    always @(*) begin
        // Unpack the flattened bus
        for (i = 0; i < NUM_CLASSES; i = i + 1) begin
            values[i] = in_vec[(i+1)*DATA_WIDTH-1 -: DATA_WIDTH];
        end

        // Initialize
        max_index = 0;
        max_val   = values[0];

        // Scan for maximum
        for (i = 1; i < NUM_CLASSES; i = i + 1) begin
            if (values[i] > max_val) begin
                max_val   = values[i];
                max_index = i[3:0];   // fit index in 4 bits
            end
        end
    end
    
endmodule

