// SPDX-License-Identifier: Apache-2.0
function automatic int unsigned lanes(input int unsigned a,i,b,k);
  int unsigned first,offset;
  first=a%b;
  offset=(((a/b)*b)+(k==0?0:i*b))%4;
  return (((1<<b)-1) & ~((1<<((i==0 || k==0)?first:0))-1))<<offset;
endfunction

task automatic transfer_block(
  input bit exclusive,
  input int unsigned addr, write, id, size, burst, prot, cache, qos, region,
  inout logic [31:0] words[$],
  input logic [31:0] masks[$],
  output logic [31:0] responses[$],
  output int unsigned status
);
  status=0; responses.delete();
  begin : execute_block
  int n,bytes,span;
  longint unsigned lo,hi;
  n=words.size();
  if(size>2 || burst>2 || id>15 || prot>7 || cache>15 || qos>15 || region>15 ||
     n<1 || n>256 || (burst==0 && n>16) ||
     (burst==2 && !(n inside {2,4,8,16}))) begin status=1; return; end
  bytes=1<<size; span=n*bytes;
  lo=addr-(addr%bytes);
  if(exclusive && (n>16 || (n&(n-1)) || span>128 || addr%span)) begin status=1; return; end
  if(burst==2) lo=(lo/span)*span;
  hi=lo+(burst==0?bytes:span)-1;
  if((burst==2 && addr%bytes) || lo[63:12]!=hi[63:12] || (masks.size()!=0 && masks.size()!=n)) begin status=1; return; end
  if(write) begin
    for(int i=0;i<n;i++)
      if(masks.size() && (masks[i] & ~lanes(addr,i,bytes,burst))) begin status=1; return; end
    awlock=exclusive; awaddr=addr; awid=id; awlen=n-1; awsize=size; awburst=burst;
    awprot=prot; awcache=cache; awqos=qos; awregion=region; awvalid=1;
    fork
      begin do sample_edge(); while(awready!==1); tick(); awvalid=0; end
      begin
        for(int j=0;j<n;j++) begin
          wdata=words[j]; wstrb=masks.size()?masks[j]:lanes(addr,j,bytes,burst);
          wlast=j==n-1; wvalid=1;
          do sample_edge(); while(wready!==1);
          tick();
        end
        wvalid=0; wlast=0;
      end
    join
    bready=1; do sample_edge(); while(bvalid!==1);
    responses.push_back(bresp);
    if(bid!==id[3:0] || (bresp!==0 && !(exclusive && bresp===1))) status=2;
    tick(); bready=0; awlock=0;
  end else begin
    arlock=exclusive; arid=id; araddr=addr; arlen=n-1; arsize=size; arburst=burst;
    arprot=prot; arcache=cache; arqos=qos; arregion=region; arvalid=1;
    do sample_edge(); while(arready!==1);
    tick(); arvalid=0; rready=1;
    for(int j=0;j<n;j++) begin
      do sample_edge(); while(rvalid!==1);
      words[j]=rdata; responses.push_back(rresp);
      if(rid!==id[3:0] || (rresp!==0 && !(exclusive && rresp===1)) || rlast!==(j==n-1)) status=2;
      if(rlast===1) break;
    end
    tick(); rready=0; arlock=0;
  end
  end
endtask


// One aligned word per distinct transaction ID. Responses are returned in request order.
task automatic issue_window(input bit is_write,input logic [31:0] addresses[$],
  inout logic [31:0] values[$],output logic [1:0] codes[$]);
  bit [15:0] seen;
  int n;
  n=addresses.size(); seen=0; codes.delete();
  if(n>16 || n==0 || (is_write && n!=values.size())) $fatal(1,"AXI window size");
  if(!is_write) values.delete();
  foreach(addresses[i]) begin
    if(addresses[i][1:0]) $fatal(1,"Expected aligned window");
    codes.push_back('x); if(!is_write) values.push_back('x);
  end
  tick();
  fork
    begin
      foreach(addresses[i]) begin
        if(is_write) begin
          awvalid=1; awaddr=addresses[i]; awid=i; awsize=2; awburst=1; awlen=0; awlock=0;
          do sample_edge(); while(awready!==1); tick(); awvalid=0;
        end else begin
          arvalid=1; araddr=addresses[i]; arid=i; arsize=2; arburst=1; arlen=0; arlock=0;
          do sample_edge(); while(arready!==1); tick(); arvalid=0;
        end
      end
    end
    begin
      if(is_write) for(int i=0;i<n;i++) begin
        wvalid=1; wlast=1; wdata=values[i]; wstrb=15;
        do sample_edge(); while(wready!==1); tick(); wvalid=0;
      end
    end
    begin
      logic [3:0] tag;
      bready=is_write; rready=!is_write;
      repeat(n) begin
        do sample_edge(); while((is_write?bvalid:rvalid)!==1);
        tag=is_write?bid:rid;
        if($isunknown(tag) || tag>=n || seen[tag]) $fatal(1,"Unexpected response ID");
        seen[tag]=1; codes[tag]=is_write?bresp:rresp;
        if(!is_write) begin
          if(rlast!==1) $fatal(1,"Expected one R beat");
          values[tag]=rdata;
        end
      end
      tick(); bready=0; rready=0;
    end
  join
endtask


// The queue index is the transaction ID. Each burst owns a slice of the flat data queue.
task automatic burst_window(input bit wr,input bit [31:0] addresses[$],
    input int unsigned lengths[$],inout logic [31:0] payload[$],
    output logic [1:0] codes[$]);
  int base[16],received[16],n,total;
  bit [15:0] done;
  n=addresses.size(); total=0; done=0; codes.delete();
  if(n==0 || n>16 || n!=lengths.size()) $fatal(1,"AXI batch size");
  foreach(addresses[j]) begin
    if(addresses[j][1:0] || !lengths[j] || lengths[j]>256 ||
       addresses[j][11:0]+4*lengths[j]>4096) $fatal(1,"AXI burst range");
    base[j]=total; total+=lengths[j]; received[j]=0; codes.push_back(0);
  end
  if(wr && payload.size()!=total) $fatal(1,"AXI data length");
  if(!wr) begin payload.delete(); repeat(total) payload.push_back('x); end
  tick();
  fork
    begin
      for(int j=0;j<n;j++) begin
        if(wr) begin
          awaddr=addresses[j]; awlen=lengths[j]-1; awid=j; awburst=1; awsize=2; awlock=0; awvalid=1;
          do sample_edge(); while(awready!==1); tick(); awvalid=0;
        end else begin
          araddr=addresses[j]; arlen=lengths[j]-1; arid=j; arburst=1; arsize=2; arlock=0; arvalid=1;
          do sample_edge(); while(arready!==1); tick(); arvalid=0;
        end
      end
    end
    begin
      if(wr) for(int j=0;j<n;j++) for(int k=0;k<lengths[j];k++) begin
        wdata=payload[base[j]+k]; wstrb=15; wlast=k+1==lengths[j]; wvalid=1;
        do sample_edge(); while(wready!==1); tick(); wvalid=0;
      end
    end
    begin
      logic [3:0] id;
      if(wr) bready=1; else rready=1;
      repeat(wr?n:total) begin
        do sample_edge(); while((wr?bvalid:rvalid)!==1);
        id=wr?bid:rid;
        if($isunknown(id) || id>=n || done[id]) $fatal(1,"AXI response ID");
        if(wr) begin codes[id]=bresp; done[id]=1; end
        else begin
          payload[base[id]+received[id]]=rdata;
          if(rresp!==0) codes[id]=rresp;
          received[id]++; done[id]=received[id]==lengths[id];
          if(rlast!==done[id]) $fatal(1,"AXI RLAST");
        end
      end
      tick(); if(wr) bready=0; else rready=0;
    end
  join
endtask


// Segment an arbitrary unaligned byte interval and reuse IDs only after draining a window.
task automatic byte_window(input bit wr,input logic [31:0] start_addr,
  inout logic [7:0] bytes[$],output logic [1:0] codes[$]);
  longint unsigned cursor,limit;
  int offset,n,beat_count;
  bit [31:0] addresses[$];
  logic [31:0] payload[$];
  int unsigned lengths[$];
  logic [1:0] rc[$];
  logic [31:0] masks[$];
  logic [31:0] word_value;
  logic [3:0] lane_mask;
  codes.delete(); cursor=start_addr; limit=cursor+bytes.size(); offset=0;
  if(limit>64'h100000000) $fatal(1,"Address overflow");
  while(cursor<limit) begin
    // At most two partial beats surround the aligned interior.
    if(cursor%4 || limit-cursor<4) begin
      n=4-cursor%4;
      if(limit-cursor<n) n=limit-cursor;
      lane_mask=0; word_value=0;
      for(int j=0;j<n;j++) begin
        lane_mask[cursor%4+j]=1;
        word_value[8*(cursor%4+j)+:8]=bytes[offset+j];
      end
      payload.delete(); payload.push_back(word_value);
      masks.delete(); masks.push_back(lane_mask);
      begin
        logic [31:0] responses[$];
        int unsigned status;
        tick();
        transfer_block(0,cursor[31:0],wr,0,2,1,0,0,0,0,payload,masks,responses,status);
        if(status && !responses.size()) $fatal(1,"Partial AXI access rejected");
        codes.push_back(responses[0][1:0]);
      end
      if(!wr) for(int j=0;j<n;j++) bytes[offset+j]=payload[0][8*(cursor%4+j)+:8];
      cursor+=n; offset+=n;
    end else begin
      addresses.delete(); lengths.delete(); payload.delete();
      while(addresses.size()<16 && limit-cursor>=4) begin
        beat_count=(4096-cursor%4096)/4;
        if(beat_count>256) beat_count=256;
        if((limit-cursor)/4<beat_count) beat_count=(limit-cursor)/4;
        addresses.push_back(cursor); lengths.push_back(beat_count);
        if(wr) repeat(beat_count) begin
          for(int j=0;j<4;j++) word_value[8*j+:8]=bytes[offset++];
          payload.push_back(word_value);
        end
        cursor+=4*beat_count;
      end
      burst_window(wr,addresses,lengths,payload,rc);
      foreach(rc[i]) codes.push_back(rc[i]);
      if(!wr) foreach(payload[i]) for(int j=0;j<4;j++) bytes[offset++]=payload[i][8*j+:8];
    end
  end
endtask


// No adjacent-byte reads. Each request is one byte on its original lane.
task automatic exact_bytes(input bit wr,input bit[31:0] address,
    inout logic[7:0] bytes[$], output logic[1:0] codes[$]);
  logic [31:0] words[$],strobes[$],responses[$];
  int unsigned status,lane;
  codes.delete();
  if(64'(address)+bytes.size()>64'h100000000) $fatal(1,"Address wrap");
  foreach(bytes[i]) begin
    lane=(address+i)%4;
    words.delete(); strobes.delete();
    words.push_back(32'(bytes[i])<<(8*lane)); strobes.push_back(1<<lane);
    transfer_block(0,address+i,wr,0,0,1,0,0,0,0,words,strobes,responses,status);
    if(!responses.size()) $fatal(1,"Missing AXI response");
    codes.push_back(responses[0][1:0]);
    if(!wr) bytes[i]=words[0][8*lane+:8];
    if(status || responses[0][1]) return;
  end
endtask
