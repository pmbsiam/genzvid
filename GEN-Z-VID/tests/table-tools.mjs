import assert from 'node:assert/strict';
import {calculateTable} from '../web/table-tools.js';
assert.deepEqual(calculateTable('Name\tQty\tCost\tTotal\nA\t2\t5\t=B2*C2\nB\t3\t4\t=B3*C3\nAll\t\t\t=SUM(D2:D3)'),[['Name','Qty','Cost','Total'],['A','2','5','10'],['B','3','4','12'],['All','','','22']]);
assert.equal(calculateTable('1\t2\t=AVERAGE(A1:B1)')[0][2],'1.5');
for(const text of ['=A1','=1/0','=window.alert(1)','=SUM(A1:A2)\n=A1','=9999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999'])assert.throws(()=>calculateTable(text));
assert.equal(calculateTable('<script>')[0][0],'<script>');console.log('PASS actual table formulas, cross-cell dependencies, range aggregation, circular reference, division-by-zero and code rejection');
