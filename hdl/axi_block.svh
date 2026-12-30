// SPDX-License-Identifier: Apache-2.0
function automatic int unsigned lanes(input int unsigned a,i,b,k);
  return ((1<<b)-1)<<((a+(k==0?0:i*b))%4);
endfunction

task automatic transfer_block(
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
  lo=addr;
  if(burst==2) lo=(lo/span)*span;
  hi=lo+(burst==0?bytes:span)-1;
  if(addr%bytes || lo[63:12]!=hi[63:12] || (masks.size()!=0 && masks.size()!=n)) begin status=1; return; end
  if(write) begin
    for(int i=0;i<n;i++)
      if(masks.size() && (masks[i] & ~lanes(addr,i,bytes,burst))) begin status=1; return; end
    awaddr=addr; awid=id; awlen=n-1; awsize=size; awburst=burst;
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
    if(bid!==id[3:0] || bresp!==0) status=2;
    tick(); bready=0;
  end else begin
    arid=id; araddr=addr; arlen=n-1; arsize=size; arburst=burst;
    arprot=prot; arcache=cache; arqos=qos; arregion=region; arvalid=1;
    do sample_edge(); while(arready!==1);
    tick(); arvalid=0; rready=1;
    for(int j=0;j<n;j++) begin
      do sample_edge(); while(rvalid!==1);
      words[j]=rdata; responses.push_back(rresp);
      if(rid!==id[3:0] || rresp!==0 || rlast!==(j==n-1)) status=2;
      if(rlast===1) break;
    end
    tick(); rready=0;
  end
  end
endtask
