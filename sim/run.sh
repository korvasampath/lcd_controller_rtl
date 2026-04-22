#!/bin/bash

rm -rf xsim.dir

xvlog ../../rtl/*.v ../../tb/tb.v
xelab tb -s tb_sim
xsim tb_sim --runall
