export function pendingReviewQuery(db, countOnly=false){
 const fields=countOnly?'id,ai_review_drafts!inner(submission_id),assignments!inner(id)':'id,user_id,submitted_at,attachment_name,assignments!inner(id,title,course_id,writing_genre,max_points,courses(title)),ai_review_drafts!inner(origin,review_state,updated_at)';
 return db.from('submissions').select(fields,countOnly?{count:'exact',head:true}:{}).eq('status','submitted').is('archived_at',null).is('assignments.archived_at',null).eq('ai_review_drafts.review_state','draft');
}
export async function pendingReviewCount(db){const result=await pendingReviewQuery(db,true);if(result.error)throw result.error;return result.count||0;}
export async function pendingReviewRows(db){const rows=[];for(let offset=0;;offset+=100){const r=await pendingReviewQuery(db).order('submitted_at',{ascending:true}).order('id',{ascending:true}).range(offset,offset+99);if(r.error)throw r.error;rows.push(...r.data);if(r.data.length<100)return rows;}}
