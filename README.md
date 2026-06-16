# AXI4-Lite Master and Slave Implementation in Verilog

## Overview

This project implements a complete AXI4-Lite communication system in Verilog HDL, consisting of both a Master and a Slave module. The design supports memory-mapped read and write transactions through the five independent AXI4-Lite channels while following the VALID-READY handshake protocol.

The slave module contains a register bank that can be accessed by the master through standard AXI4-Lite transactions. The implementation demonstrates address decoding, write strobes, transaction synchronization, response generation, and concurrent read/write operation handling.

The project serves as an educational implementation of one of the most widely used on-chip communication protocols in FPGA and ASIC designs.

---

## Features

* Complete AXI4-Lite Master implementation
* Complete AXI4-Lite Slave implementation
* Independent Read and Write Channels
* VALID-READY handshake mechanism
* Memory-mapped register interface
* Byte-level write support using WSTRB
* Read response generation
* Write response generation
* Concurrent read and write transaction support
* Fully synthesizable Verilog RTL

---

## AXI4-Lite Architecture

AXI4-Lite is a simplified version of the AXI protocol designed for low-bandwidth register access.

The protocol consists of five independent channels:

### Write Address Channel (AW)

* AWADDR
* AWVALID
* AWREADY

Used to transfer the target write address.

---

### Write Data Channel (W)

* WDATA
* WSTRB
* WVALID
* WREADY

Used to transfer write data and byte enables.

---

### Write Response Channel (B)

* BRESP
* BVALID
* BREADY

Used by the slave to indicate write completion status.

---

### Read Address Channel (AR)

* ARADDR
* ARVALID
* ARREADY

Used to transfer the target read address.

---

### Read Data Channel (R)

* RDATA
* RRESP
* RVALID
* RREADY

Used by the slave to return requested data.

---

## Design Architecture

### Slave Module

The AXI4-Lite slave contains:

* Four 32-bit memory-mapped registers
* Address decoder
* Read data generation logic
* Write data handling logic
* Write strobe support
* Response generation logic

Register mapping:

| Address | Register   |
| ------- | ---------- |
| 0x0     | Register 0 |
| 0x4     | Register 1 |
| 0x8     | Register 2 |
| 0xC     | Register 3 |

---

### Master Module

The AXI4-Lite master handles:

* Write transaction initiation
* Read transaction initiation
* Address channel control
* Data channel control
* Response handling
* Transaction completion indication

Separate internal control paths are maintained for read and write operations, allowing both transaction types to operate independently.

---

## Write Transaction Flow

1. Master asserts AWVALID with target address.
2. Slave asserts AWREADY.
3. Address handshake completes.
4. Master asserts WVALID with write data.
5. Slave asserts WREADY.
6. Data handshake completes.
7. Slave updates register contents.
8. Slave generates write response.
9. Master accepts response using BREADY.
10. Transaction completes.

---

## Read Transaction Flow

1. Master asserts ARVALID with target address.
2. Slave asserts ARREADY.
3. Address handshake completes.
4. Slave reads requested register.
5. Slave asserts RVALID and places data on RDATA.
6. Master accepts data using RREADY.
7. Transaction completes.

---

## Byte Enable Support

The design supports partial register updates through the WSTRB signal.

Each bit of WSTRB corresponds to one byte of the 32-bit data word.

Example:

WSTRB = 4'b0011

Only the lower two bytes are updated while the upper bytes remain unchanged.

This feature closely matches real AXI4-Lite peripheral implementations used in FPGA and ASIC designs.

---

## Verification Strategy

The design was verified using a dedicated Verilog testbench covering:

* Single write transactions
* Single read transactions
* Multiple consecutive transactions
* Register bank verification
* Byte-enable write operations
* Concurrent read and write operations
* Handshake protocol validation
* Reset behavior verification

---

## Advantages

* Demonstrates industry-standard AXI4-Lite protocol implementation
* Modular master and slave architecture
* Supports partial register writes using WSTRB
* Independent read and write transaction handling
* Fully synthesizable RTL design
* Suitable for FPGA implementation
* Reusable as a memory-mapped peripheral interface

---

## Limitations

* Supports only four internal registers
* Fixed data width and address map
* Does not implement burst transfers
* Does not support AXI4 full protocol features such as IDs and out-of-order transactions

---

## Future Improvements

* Parameterized register bank size
* AXI4 Full protocol support
* Burst transaction implementation
* Interrupt support
* Pipelined transaction handling
* UVM-based verification environment
* Formal protocol verification
* Integration with processor-based SoC systems

---

## Industry Relevance

AXI4-Lite is widely used in FPGA and ASIC designs for configuring peripherals, accessing control/status registers, and connecting processors to custom hardware accelerators.

This project demonstrates practical understanding of bus protocols, handshake mechanisms, memory-mapped interfaces, and RTL design concepts commonly evaluated during Digital Design, RTL Design, Design Verification, and SoC Design interviews.
