import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const source=readFileSync(new URL('../online-app.js',import.meta.url),'utf8');
const start=source.indexOf('  function hasEnrollmentOrPlan('),end=source.indexOf('  function cards(',start);
assert.ok(start>0&&end>start);
const check=Function('c','subscriptions','enrollments','courseOnly','staffRole',source.slice(start,end)+';return [hasAccess(c),hasEnrollmentOrPlan(c)]');
const future=new Date(Date.now()+86400000).toISOString(),past=new Date(Date.now()-86400000).toISOString();
const course={id:'x',visibility:'catalog',published:true,required_plan:'basic',is_free:false};
const sub={plan_id:'basic',status:'active',valid_until:future};
for(const plan of ['basic','plus','prime']){
 for(const required of ['basic','plus','prime']){
  const allow=plan===required||plan==='prime';
  assert.deepEqual(check({...course,required_plan:required},[{...sub,plan_id:plan}],[],false,null),[allow,allow]);
 }
}
const deny=[false,false],allow=[true,true];
for(const patch of [{status:'cancelled'},{status:'pending'},{status:'past_due'},{valid_until:past},{valid_until:null},{plan_id:'invalid'}])
 assert.deepEqual(check(course,[{...sub,...patch}],[],false,null),deny);
for(const patch of [{visibility:'private'},{published:false},{required_plan:null}])
 assert.deepEqual(check({...course,...patch},[{...sub,plan_id:'prime'}],[],false,null),deny);
assert.deepEqual(check(course,[sub],[],true,null),deny);
assert.deepEqual(check(course,[],[],false,null),deny);
assert.deepEqual(check({...course,visibility:'private'},[],[{course_id:'x',valid_until:null}],true,null),allow);
assert.deepEqual(check(course,[],[{course_id:'x',valid_until:past}],false,null),deny);
assert.deepEqual(check({...course,is_free:true},[],[],false,null),[true,false]);
assert.deepEqual(check({...course,visibility:'private',is_free:true},[],[],false,null),deny);
assert.deepEqual(check({...course,published:false},[],[],false,'teacher'),[true,false]);
console.log('25 cenários de acesso aprovados');