import {describe,it,expect} from 'vitest';
import {sameRoster,tournamentDrawOrder} from './tournament-order';
describe('complete tournament roster with availability priority',()=>{
  const ids=Array.from({length:14},(_,i)=>String(i));
  it('includes all 14 metegol players, including six busy players',()=>{
    const free=(id:string)=>Number(id)<8;
    const order=tournamentDrawOrder(ids,true,free,()=>0.4);
    expect([...order].sort()).toEqual([...ids].sort());
    // Seven pairs: one bye (two players), then three first-round matches.
    expect(order.slice(2,10).every(free)).toBe(true);
    expect(order.slice(0,2).every(id=>!free(id))).toBe(true);
  });
  it('keeps all FIFA players and leaves available players in initial matches',()=>{
    const order=tournamentDrawOrder(ids,false,id=>Number(id)<8,()=>0.4);
    expect(new Set(order).size).toBe(14);
    expect(order.slice(2,10).every(id=>Number(id)<8)).toBe(true);
  });
  it('still builds the entire tournament when everyone is occupied',()=>{
    expect(tournamentDrawOrder(ids,true,()=>false,()=>0.4).sort()).toEqual([...ids].sort());
  });
  it('detects a newly selected roster before drawing a stale saved roster',()=>{
    expect(sameRoster(ids,ids.slice(0,8))).toBe(false);
    expect(sameRoster([...ids].reverse(),ids)).toBe(true);
  });
});
