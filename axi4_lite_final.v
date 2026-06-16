module axi4_lite_final #(       //slave device
parameter addr_width=4,
parameter data_width=32
)

(
input clk,
input reset,   		//active low 0:reset 

//write address channel
input [addr_width-1:0] awaddr,
input awaddr_valid,
output reg awready,   //signal from slave to get the address

//write data channel
input [data_width-1:0] wdata,
input [(data_width/8)-1:0] wstrb,
input wdata_valid,
output reg wready,   //signal from slave that it is ready to accept the data

//write response
input bready,        //master tells that i am ready to receive response
output reg [1:0]bdata, //we only care about response 00 that is successful
output reg bvalid,   //response from slave that i have finished the write

//read address channel
input [addr_width-1:0] araddr,  //address given by master
input araddr_valid,   //signal given by master
output reg arready,  //from slave that it is ready to receive address

//read data channel
input rready,      //master says i am ready to get the data
output reg rvalid,  //slave that it is ready to give the data to master
output reg [data_width-1:0]rdata,
output reg [1:0]rresp  
);
integer i;
reg [data_width-1:0]register[3:0];  
reg [addr_width-1:0]addr_reg;
reg [data_width-1:0]data_reg;
reg [(data_width/8)-1:0]strb_reg;
reg aw_done,w_done;  //indicates the arrival of address and data
reg ar_done;
reg [addr_width-1:0]rdaddr_reg;

  
integer j;


//write address channel
always@(posedge clk) begin
if(!reset) begin
addr_reg<=0;
awready<=0;
aw_done<=0;
end
else begin
if(bvalid && bready) begin
aw_done<=0;
end
if(!aw_done) begin   //here we are not writing the data to memory just taking the address so bvalid isnt considered here
awready <=1;
	if(awready && awaddr_valid) begin
	addr_reg<=awaddr;
	aw_done <=1;
	awready<=0;
	end
	end
else begin
awready <=0;
end
end
end


//write data channel
always@(posedge clk) begin
if(!reset)begin
wready<=0;
data_reg<=0;
strb_reg<=0;
w_done<=0;
end
else begin
if(bvalid && bready) begin
w_done<=0;
end
if(!w_done) begin
wready<=1;
	if(wready && wdata_valid) begin
	data_reg<=wdata;
	strb_reg<=wstrb;
	w_done<=1;
	wready<=0;
	end
	end
else begin
wready<=0;
end
end
end
//writing data into register
always@(posedge clk) begin
if(!reset) begin
   for(j=0;j<4;j=j+1)
            register[j] <= 0;
bvalid <=0;
bdata <=2'b0;
end
else begin
if(aw_done && w_done && !bvalid)begin
for(i=0;i<(data_width/8);i=i+1)begin
	if(strb_reg[i]) begin
	case(addr_reg[3:2])
	2'b00 : register[0][i*8+:8] <= data_reg[i*8+:8];
	2'b01 : register[1][i*8+:8] <= data_reg[i*8+:8];
	2'b10 : register[2][i*8+:8] <= data_reg[i*8+:8];
	2'b11 : register[3][i*8+:8] <= data_reg[i*8+:8];
	endcase
	end
end
bvalid<=1;
bdata<=2'b00;
end
if(bvalid && bready) begin
bvalid<=0;
end
end
end


//read address and data
always@(posedge clk)begin
if(!reset)begin
rdaddr_reg<=0;
ar_done<=1'b0;
rvalid<=1'b0;
arready<=1'b0;
end
else begin
if(!ar_done) begin
arready<=1;
	if(arready && araddr_valid)begin
	rdaddr_reg<=araddr;
	ar_done<=1;
	arready<=0;
	end
end
if (ar_done && !rvalid) begin
	case(rdaddr_reg[3:2])
	 2'b00: rdata <= register[0];
    2'b01: rdata <= register[1];
    2'b10: rdata <= register[2];
    2'b11: rdata <= register[3];
	endcase
	rvalid <=1'b1;
	rresp <= 2'b00;
end

if(rvalid && rready)begin
rvalid<=0;
ar_done<=0;
end
end
end
endmodule



module axi4_lite_master #(
    parameter addr_width = 4,
    parameter data_width = 32
)(
    input clk,
    input reset,

    // Write address channel
    output reg [addr_width-1:0]     awaddr,
    output reg                      awaddr_valid,
    input                           awready,

    // Write data channel
    output reg [data_width-1:0]     wdata,
    output reg [(data_width/8)-1:0] wstrb,
    output reg                      wdata_valid,
    input                           wready,

    // Write response channel
    output reg                      bready,
    input      [1:0]                bdata,
    input                           bvalid,

    // Read address channel
    output reg [addr_width-1:0]     araddr,
    output reg                      araddr_valid,
    input                           arready,

    // Read data channel
    output reg                      rready,
    input                           rvalid,
    input      [data_width-1:0]     rdata,
    input      [1:0]                rresp,

    // User interface
    input                           start_write,
    input                           start_read,
    input      [addr_width-1:0]     wr_addr_in,
    input      [addr_width-1:0]     rd_addr_in,
    input      [data_width-1:0]     data_in,
    input      [(data_width/8)-1:0] strb_in,
    output reg                      write_done,
    output reg                      read_done,
    output reg [data_width-1:0]     data_out
);

// Internal flags — write and read FULLY independent
reg wr_busy;
reg rd_busy;
reg aw_done;
reg w_done;
reg ar_done;

//--------------------------------------------------
// Write busy control
//--------------------------------------------------
always @(posedge clk) begin
    if (!reset) begin
        wr_busy    <= 0;
        write_done <= 0;
        awaddr     <= 0;
        wdata      <= 0;
        wstrb      <= 0;
    end
    else begin
        write_done <= 0; // pulse for 1 cycle

        // start write independently
        // no check on rd_busy — concurrent allowed!
        if (start_write && !wr_busy) begin
            wr_busy <= 1;
            awaddr  <= wr_addr_in;
            wdata   <= data_in;
            wstrb   <= strb_in;
        end

        if (bvalid && bready) begin
            wr_busy    <= 0;
            write_done <= 1;
        end
    end
end

//--------------------------------------------------
// Read busy control
//--------------------------------------------------
always @(posedge clk) begin
    if (!reset) begin
        rd_busy   <= 0;
        read_done <= 0;
        araddr    <= 0;
        data_out  <= 0;
    end
    else begin
        read_done <= 0; // pulse for 1 cycle

        // start read independently
        // no check on wr_busy — concurrent allowed!
        if (start_read && !rd_busy) begin
            rd_busy <= 1;
            araddr  <= rd_addr_in;
        end

        if (rvalid && rready) begin
            rd_busy   <= 0;
            data_out  <= rdata;
            read_done <= 1;
        end
    end
end

//--------------------------------------------------
// Write address channel
//--------------------------------------------------
always @(posedge clk) begin
    if (!reset) begin
        awaddr_valid <= 0;
        aw_done      <= 0;
    end
    else begin
        if (bvalid && bready)
            aw_done <= 0;

        if (wr_busy && !aw_done) begin
            awaddr_valid <= 1;
            if (awaddr_valid && awready) begin
                awaddr_valid <= 0;
                aw_done      <= 1;
            end
        end
        else begin
            awaddr_valid <= 0;
        end
    end
end

//--------------------------------------------------
// Write data channel
//--------------------------------------------------
always @(posedge clk) begin
    if (!reset) begin
        wdata_valid <= 0;
        w_done      <= 0;
    end
    else begin
        if (bvalid && bready)
            w_done <= 0;

        if (wr_busy && !w_done) begin
            wdata_valid <= 1;
            if (wdata_valid && wready) begin
                wdata_valid <= 0;
                w_done      <= 1;
            end
        end
        else begin
            wdata_valid <= 0;
        end
    end
end

//--------------------------------------------------
// Write response channel
//--------------------------------------------------
always @(posedge clk) begin
    if (!reset) begin
        bready <= 0;
    end
    else begin
        if (aw_done && w_done && !bready)
            bready <= 1;

        if (bvalid && bready)
            bready <= 0;
    end
end

//--------------------------------------------------
// Read address channel
//--------------------------------------------------
always @(posedge clk) begin
    if (!reset) begin
        araddr_valid <= 0;
        ar_done      <= 0;
    end
    else begin
        if (rvalid && rready)
            ar_done <= 0;

        if (rd_busy && !ar_done) begin
            araddr_valid <= 1;
            if (araddr_valid && arready) begin
                araddr_valid <= 0;
                ar_done      <= 1;
            end
        end
        else begin
            araddr_valid <= 0;
        end
    end
end

//--------------------------------------------------
// Read data channel
//--------------------------------------------------
always @(posedge clk) begin
    if (!reset) begin
        rready <= 0;
    end
    else begin
        if (ar_done && !rready)
            rready <= 1;

        if (rvalid && rready)
            rready <= 0;
    end
end

endmodule
