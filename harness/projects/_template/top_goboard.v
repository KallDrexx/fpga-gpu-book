// Step X.Y -- <title> (Go Board top level)
//
// Keep this file thin: pins in, pins out, instantiate portable modules from rtl/.
// Port names must match boards/goboard/goboard.pcf.

`default_nettype none

module top_goboard (
   // remove any unused wires
   input wire  i_Clk,
   input wire  i_Switch_1,
   input wire  i_Switch_2,
   input wire  i_Switch_3,
   input wire  i_Switch_4,
   input wire  i_UART_RX,

   output wire o_LED_1,
   output wire o_LED_2,
   output wire o_LED_3,
   output wire o_LED_4,

   output wire o_Segment1_A,
   output wire o_Segment1_B,
   output wire o_Segment1_C,
   output wire o_Segment1_D,
   output wire o_Segment1_E,
   output wire o_Segment1_F,
   output wire o_Segment1_G,

   output wire o_Segment2_A,
   output wire o_Segment2_B,
   output wire o_Segment2_C,
   output wire o_Segment2_D,
   output wire o_Segment2_E,
   output wire o_Segment2_F,
   output wire o_Segment2_G,

   output wire o_UART_TX,
   
   output wire o_VGA_HSync,
   output wire o_VGA_VSync,
   output wire o_VGA_Red_0,
   output wire o_VGA_Red_1,
   output wire o_VGA_Red_2,
   output wire o_VGA_Grn_0,
   output wire o_VGA_Grn_1,
   output wire o_VGA_Grn_2,
   output wire o_VGA_Blu_0,
   output wire o_VGA_Blu_1,
   output wire o_VGA_Blu_2
);

endmodule // top_goboard

`default_nettype wire
