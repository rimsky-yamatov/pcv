10 ON ERROR GOTO 100
20 PRINT "start"
30 X=1/0
40 PRINT "after div"
50 DIM A(3): A(9)=1
60 PRINT "after subscript"
70 ERROR 53
80 PRINT "end main": END
100 PRINT "error"; ERR; "at line"; ERL
110 RESUME NEXT
