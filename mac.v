`timescale 1ns / 1ps
module mac (
    input en,
    input    signed [15:0] a,  
    input    signed [15:0] b,  
    output   signed [46:0] acc 
);
    reg [46:0] acc_unsigned;
    always @(*) begin
    if(en)
        acc_unsigned  = (a * b) ;
    end
    
    assign acc = acc_unsigned <<7;
endmodule