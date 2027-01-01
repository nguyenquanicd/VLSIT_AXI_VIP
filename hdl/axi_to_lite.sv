// SPDX-License-Identifier: Apache-2.0
// Same-clock AXI4 to AXI4-Lite conversion. Read and write directions are independent.
module axi_to_lite #(
  parameter int AW=40,DW=128,IW=8,LAW=AW,LDW=32,LIW=0,
  parameter bit ALIGN_LITE_ADDRESSES=(DW<LDW),
  parameter bit TRANSLATE_ADDRESS=0,
  parameter logic [AW-1:0] FULL_BASE='0,
  parameter logic [AW:0] FULL_LIMIT=65'd1<<AW,
  parameter logic [LAW-1:0] LITE_BASE='0
) (axi_wide_if full, axi_lite_if.manager lite);
  timeunit 1ns; timeprecision 1ps;
  localparam int FB=DW/8,LB=LDW/8;
  localparam logic [1:0] OKAY=2'b00,SLVERR=2'b10,DECERR=2'b11;
  typedef logic [64:0] address_t;

  typedef struct packed {
    logic [AW-1:0] start;
    logic [IW-1:0] id;
    logic [7:0] len;
    logic [2:0] size;
    logic [1:0] burst;
    logic [2:0] prot;
    logic exclusive;
  } command_t;
  typedef enum {W_ADDR,W_BEAT,W_LITE_SEND,W_LITE_RESP,W_RESP} write_state_t;
  typedef enum {R_ADDR,R_LITE_SEND,R_LITE_RESP,R_RESP} read_state_t;
  write_state_t w_state;
  read_state_t r_state;
  command_t write_cmd,read_cmd;
  wire command_t incoming_aw='{full.awaddr,full.awid,full.awlen,full.awsize,
                               full.awburst,full.awprot,full.awlock};
  wire command_t incoming_ar='{full.araddr,full.arid,full.arlen,full.arsize,
                               full.arburst,full.arprot,full.arlock};
  wire alive=full.rst_n && lite.rst_n;

  address_t w_addr,w_piece,r_addr,r_piece;
  int unsigned w_left,r_left;
  logic [1:0] w_code,r_code;
  wire [1:0] lite_b_code=(LIW>0 && lite.bid!=='0)?SLVERR:lite.bresp;
  wire [1:0] lite_r_code=(LIW>0 && lite.rid!=='0)?SLVERR:lite.rresp;
  bit w_reject,r_reject,w_aw_pending,w_data_pending,w_buffer_valid;
  logic [DW-1:0] w_buffer_data,r_data;
  logic [FB-1:0] w_buffer_mask;
  logic w_buffer_last;

  initial begin
    if(AW<12 || AW>64 || LAW<1 || LAW>64 || IW<1 || LIW<0 ||
       !(LDW inside {32,64}) || DW<8 || DW>1024 || (DW & (DW-1)))
      $fatal(1,"AXI4 to AXI4-Lite geometry");
    if($bits(full.awaddr)!=AW || $bits(full.wdata)!=DW || $bits(full.awid)!=IW ||
       $bits(lite.awaddr)!=LAW || $bits(lite.wdata)!=LDW ||
       $bits(lite.awid)!=(LIW>0?LIW:1))
      $fatal(1,"AXI4 to AXI4-Lite port width mismatch");
    if(TRANSLATE_ADDRESS &&
       ($isunknown({FULL_BASE,FULL_LIMIT,LITE_BASE}) ||
        address_t'(FULL_LIMIT)<=address_t'(FULL_BASE) || address_t'(FULL_LIMIT)>(65'd1<<AW) ||
        address_t'(LITE_BASE)+address_t'(FULL_LIMIT)-address_t'(FULL_BASE)>(65'd1<<LAW) ||
        FULL_BASE%LB || FULL_LIMIT%LB || LITE_BASE%LB))
      $fatal(1,"AXI4 to AXI4-Lite address window geometry");
  end

  function automatic address_t align_down(input address_t addr,input int unsigned width);
    return addr & ~(address_t'(width)-1'b1);
  endfunction

  function automatic address_t beat_end(input address_t addr,input logic [2:0] size);
    int unsigned bytes;
    bytes=1<<size;
    return align_down(addr,bytes)+bytes;
  endfunction

  function automatic logic [LAW-1:0] lite_address(input address_t piece);
    address_t selected;
    selected=ALIGN_LITE_ADDRESSES ? align_down(piece,LB) : piece;
    if(TRANSLATE_ADDRESS)
      selected=selected-address_t'(FULL_BASE)+address_t'(LITE_BASE);
    return LAW'(selected);
  endfunction

  function automatic address_t following_beat(input command_t cmd,input address_t addr);
    address_t bound,next_addr;
    int unsigned bytes,span;
    bytes=1<<cmd.size;
    if(cmd.burst==0) return addr;
    next_addr=beat_end(addr,cmd.size);
    if(cmd.burst==1) return next_addr;
    span=(int'(cmd.len)+1)*bytes;
    bound=align_down(address_t'(cmd.start),span);
    return next_addr==bound+span?bound:next_addr;
  endfunction

  function automatic bit legal_command(input command_t cmd);
    address_t low,limit;
    int unsigned bytes,beats;
    if($isunknown(cmd) || cmd.size>$clog2(FB) || cmd.burst==3) return 0;
    bytes=1<<cmd.size; beats=int'(cmd.len)+1;
    low=address_t'(cmd.start);
    case(cmd.burst)
      0: begin
        if(beats>16) return 0;
        limit=beat_end(low,cmd.size);
      end
      1: limit=align_down(low,bytes)+beats*bytes;
      2: begin
        if(!(beats inside {2,4,8,16}) || align_down(low,bytes)!=low) return 0;
        low=align_down(low,beats*bytes);
        limit=low+beats*bytes;
      end
      default:return 0;
    endcase
    if((low>>12)!=((limit-1)>>12) || limit>(65'd1<<AW)) return 0;
    if(TRANSLATE_ADDRESS)
      return low>=address_t'(FULL_BASE) && limit<=address_t'(FULL_LIMIT);
    return limit<=(65'd1<<LAW);
  endfunction

  function automatic bit legal_strobes(input logic [FB-1:0] mask,input address_t start_addr,
      input logic [2:0] size);
    address_t origin,limit,at_byte;
    origin=align_down(start_addr,FB); limit=beat_end(start_addr,size);
    if($isunknown(mask)) return 0;
    for(int i=0;i<FB;i++) begin
      at_byte=origin+i;
      if(mask[i] && (at_byte<start_addr || at_byte>=limit)) return 0;
    end
    return 1;
  endfunction

  function automatic logic [1:0] combine_response(input logic [1:0] first_response,next_response);
    if(first_response inside {SLVERR,DECERR}) return first_response;
    case(next_response)
      OKAY,SLVERR,DECERR:return next_response;
      default:return SLVERR;
    endcase
  endfunction

  function automatic int unsigned burst_beats(input logic [7:0] len);
    return $isunknown(len)?1:int'(len)+1;
  endfunction

  function automatic logic [DW-1:0] merge_read(input logic [DW-1:0] collected,
      input logic [LDW-1:0] word_data,input address_t piece,first,limit);
    logic [DW-1:0] result;
    address_t at_byte,base;
    result=collected; base=align_down(piece,LB);
    for(int i=0;i<LB;i++) begin
      at_byte=base+i;
      if(at_byte>=piece && at_byte>=first && at_byte<limit)
        result[8*(at_byte%FB)+:8]=word_data[8*i+:8];
    end
    return result;
  endfunction

  assign full.awready=alive && w_state==W_ADDR;
  assign full.wready=alive && !w_buffer_valid && (w_state inside {W_ADDR,W_BEAT});
  assign full.bvalid=alive && w_state==W_RESP;
  assign full.bid=write_cmd.id,full.bresp=w_code,full.buser='0;
  assign full.arready=alive && r_state==R_ADDR;
  assign full.rvalid=alive && r_state==R_RESP;
  assign full.rid=read_cmd.id,full.rresp=r_code,full.rdata=r_data;
  assign full.rlast=r_left==1,full.ruser='0;

  assign lite.awaddr=lite_address(w_piece),
         lite.awprot=write_cmd.prot,lite.awid='0;
  assign lite.awvalid=alive && w_state==W_LITE_SEND && w_aw_pending;
  assign lite.wvalid=alive && w_state==W_LITE_SEND && w_data_pending;
  assign lite.bready=alive && w_state==W_LITE_RESP;
  assign lite.araddr=lite_address(r_piece),
         lite.arprot=read_cmd.prot,lite.arid='0;
  assign lite.arvalid=alive && r_state==R_LITE_SEND;
  assign lite.rready=alive && r_state==R_LITE_RESP;

  always_comb begin
    address_t base,at_byte,limit;
    base=align_down(w_piece,LB);
    limit=beat_end(w_addr,write_cmd.size);
    lite.wdata='0; lite.wstrb='0;
    for(int i=0;i<LB;i++) begin
      at_byte=base+i;
      if(at_byte>=w_piece && at_byte<limit) begin
        lite.wdata[8*i+:8]=w_buffer_data[8*(at_byte%FB)+:8];
        lite.wstrb[i]=w_buffer_mask[at_byte%FB];
      end
    end
  end

  // AW and W can arrive independently; the skid entry belongs to the next AW.
  task automatic retire_write_beat(input logic [1:0] response);
    w_code<=combine_response(w_code,response);
    w_buffer_valid<=0;
    if(w_left==1 || w_buffer_last===1) w_state<=W_RESP;
    else begin
      w_left<=w_left-1;
      w_addr<=following_beat(write_cmd,w_addr);
      w_state<=W_BEAT;
    end
  endtask

  always @(posedge full.clk or negedge alive) begin
    if(alive!==1) begin
      w_state<=W_ADDR; write_cmd<='0; w_addr<='0; w_piece<='0;
      w_left<=0; w_code<=OKAY; w_reject<=0;
      w_aw_pending<=0; w_data_pending<=0; w_buffer_valid<=0;
      w_buffer_data<='0; w_buffer_mask<='0; w_buffer_last<=0;
    end else begin
      if(full.wvalid===1 && full.wready) begin
        w_buffer_valid<=1;
        w_buffer_data<=full.wdata; w_buffer_mask<=full.wstrb; w_buffer_last<=full.wlast;
      end
      case(w_state)
        W_ADDR: if(full.awvalid===1) begin
          bit legal;
          legal=legal_command(incoming_aw);
          write_cmd<=incoming_aw;
          w_addr<=address_t'(incoming_aw.start); w_left<=burst_beats(incoming_aw.len);
          w_reject<=!legal || incoming_aw.exclusive;
          w_code<=legal?OKAY:DECERR;
          w_state<=W_BEAT;
        end
        W_BEAT: if(w_buffer_valid) begin
          if(w_buffer_last!==(w_left==1)) retire_write_beat(SLVERR);
          else if(w_reject) retire_write_beat(OKAY);
          else if(!legal_strobes(w_buffer_mask,w_addr,write_cmd.size)) retire_write_beat(SLVERR);
          else begin
            w_piece<=w_addr;
            w_aw_pending<=1; w_data_pending<=1;
            w_state<=W_LITE_SEND;
          end
        end
        W_LITE_SEND: begin
          if(lite.awready===1) w_aw_pending<=0;
          if(lite.wready===1) w_data_pending<=0;
          if((!w_aw_pending || lite.awready===1) && (!w_data_pending || lite.wready===1))
            w_state<=W_LITE_RESP;
        end
        W_LITE_RESP: if(lite.bvalid===1) begin
          address_t next_piece;
          next_piece=align_down(w_piece,LB)+LB;
          if(next_piece>=beat_end(w_addr,write_cmd.size)) retire_write_beat(lite_b_code);
          else begin
            w_code<=combine_response(w_code,lite_b_code);
            w_piece<=next_piece;
            w_aw_pending<=1; w_data_pending<=1;
            w_state<=W_LITE_SEND;
          end
        end
        W_RESP: if(full.bready===1) w_state<=W_ADDR;
        default: w_state<=W_ADDR;
      endcase
    end
  end

  always_ff @(posedge full.clk or negedge alive) begin
    if(alive!==1) begin
      r_state<=R_ADDR; read_cmd<='0; r_addr<='0; r_piece<='0;
      r_left<=0; r_code<=OKAY; r_reject<=0; r_data<='0;
    end else case(r_state)
      R_ADDR: if(full.arvalid===1) begin
        bit legal;
        legal=legal_command(incoming_ar);
        read_cmd<=incoming_ar;
        r_addr<=address_t'(incoming_ar.start); r_piece<=address_t'(incoming_ar.start);
        r_left<=burst_beats(incoming_ar.len); r_data<='0;
        r_code<=legal?OKAY:DECERR; r_reject<=!legal;
        r_state<=legal?R_LITE_SEND:R_RESP;
      end
      R_LITE_SEND: if(lite.arready===1) r_state<=R_LITE_RESP;
      R_LITE_RESP: if(lite.rvalid===1) begin
        address_t limit,next_piece;
        limit=beat_end(r_addr,read_cmd.size);
        next_piece=align_down(r_piece,LB)+LB;
        r_data<=merge_read(r_data,lite.rdata,r_piece,r_addr,limit);
        r_code<=combine_response(r_code,lite_r_code);
        if(next_piece>=limit) r_state<=R_RESP;
        else begin
          r_piece<=next_piece;
          r_state<=R_LITE_SEND;
        end
      end
      R_RESP: if(full.rready===1) begin
        if(r_left==1) r_state<=R_ADDR;
        else begin
          r_left<=r_left-1;
          r_data<='0;
          if(!r_reject) begin
            r_addr<=following_beat(read_cmd,r_addr);
            r_piece<=following_beat(read_cmd,r_addr);
            r_code<=OKAY;
            r_state<=R_LITE_SEND;
          end
        end
      end
      default: r_state<=R_ADDR;
    endcase
  end
endmodule
