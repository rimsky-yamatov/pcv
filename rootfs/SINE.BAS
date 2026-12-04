10 REM draw a sine wave and a circle with native graphics
20 CLS
30 LINE (0,240)-(639,240),8
40 FOR X=0 TO 639
50 Y=240-100*SIN(X/40)
60 PSET (X,Y),6
70 NEXT X
80 CIRCLE (320,240),150,2
90 LOCATE 0,0: PRINT "Press any key"
100 A$=INKEY$: IF A$="" THEN 100
