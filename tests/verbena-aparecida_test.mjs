import assert from 'node:assert/strict';
import { isVerbenaAssignment, VERBENA_CLASSROOM, VERBENA_COURSE, VERBENA_RUBRIC,
  validateVerbenaReview, verbenaCriteria, verbenaFormat } from '../verbena-aparecida.mjs';
import { finalEssayScore, reportParts } from '../bv-essay-report.js';

const assignment = {course_id:VERBENA_COURSE,classroom_id:VERBENA_CLASSROOM,writing_genre:'dissertacao'};
assert.equal(isVerbenaAssignment(assignment),true);
assert.equal(isVerbenaAssignment({...assignment,classroom_id:null}),false);
assert.equal(isVerbenaAssignment({...assignment,writing_genre:'enem'}),false);

const fixture = (scores, zero_reason='') => ({
  ...Object.fromEntries(verbenaCriteria.map(({key},i) => [
    key, {score:scores[i],comment:'Justificativa sintética do critério.'},
  ])),
  zero_reason,
  general_feedback:'Parecer sintético para testar a rubrica.',
  improvements:'',
});
assert.deepEqual(verbenaFormat().schema.required,
  ['c1','c2','c3','c4','zero_reason','identification_observed','general_feedback','improvements']);
for (const [scores, expected] of [[[20,20,20,40],100],[[10,10,10,20],50],[[8,8,8,16],40]]) {
  const review = validateVerbenaReview(fixture(scores));
  assert.equal(review.competencies._rubric,VERBENA_RUBRIC);
  const report = reportParts({...review,writing_genre:'dissertacao'});
  assert.deepEqual(report.criteria.map(({max})=>Number(max)),[20,20,20,40]);
  assert.equal(report.verbenaScore,expected);
}
for (const zero of ['fuga_tema','sem_texto','letra_ilegivel']) {
  assert.equal(validateVerbenaReview(fixture([0,0,0,0],zero)).competencies._zero_reason,zero);
  assert.throws(()=>validateVerbenaReview(fixture([0,0,0,1],zero)));
}
for (const invalid of [[21,0,0,0],[0,0,0,41],[0,0,0,2.5],[-1,0,0,0]]) {
  assert.throws(()=>validateVerbenaReview(fixture(invalid)));
}
const sample = validateVerbenaReview(fixture([15,16,17,35]));
assert.equal(finalEssayScore({...sample,score:8.3},10),'Verbena/UFG: 83 / 100 · BoniVerso: 8,3 / 10');
assert.equal(finalEssayScore({score:8.3},10),'Nota 8,3 / 10');
const legacy = reportParts({writing_genre:'dissertacao',competencies:{c1:{score:140,comment:'Exemplo anterior'}}});
assert.equal(legacy.verbenaScore,undefined);
assert.equal(legacy.criteria[0].score,'1,4');
console.log('Rubrica Verbena, escopo, limites, zeramento e relatório anterior verificados.');

const identified = validateVerbenaReview({...fixture([15,16,17,35]),identification_observed:true});
assert.match(identified.general_feedback,/evite colocar seu nome/);
assert.equal(reportParts({...identified,writing_genre:'dissertacao'}).verbenaScore,83);
assert.throws(()=>validateVerbenaReview(fixture([0,0,0,0],'identificacao')));
