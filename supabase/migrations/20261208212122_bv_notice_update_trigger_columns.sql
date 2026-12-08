drop trigger boniverso_notice_lesson_v200 on public.lessons;
create trigger boniverso_notice_lesson_v200 after insert or update of published,course_id,title,description,video_provider,video_reference,duration_seconds on public.lessons for each row execute function private.boniverso_auto_notice_v200();
drop trigger boniverso_notice_video_v200 on public.boniverso_course_videos;
create trigger boniverso_notice_video_v200 after insert or update of is_published,status,course_id,classroom_id,title,description,module_id,storage_key on public.boniverso_course_videos for each row execute function private.boniverso_auto_notice_v200();
drop trigger boniverso_notice_material_v200 on public.boniverso_learning_resources;
create trigger boniverso_notice_material_v200 after insert or update of published,course_id,module_id,kind,title,description,storage_path,attachment_path on public.boniverso_learning_resources for each row execute function private.boniverso_auto_notice_v200();
drop trigger boniverso_notice_repertoire_v200 on public.boniverso_weekly_repertoires;
create trigger boniverso_notice_repertoire_v200 after insert or update of published,classroom_id,section_id,title,description,pdf_path,week_start on public.boniverso_weekly_repertoires for each row execute function private.boniverso_auto_notice_v200();
