/* Controles de PDF para Safari/iOS e outros navegadores. URLs locais de curta duração,
   sem envio dos arquivos a terceiros. A navegação do PDF usa links reais. */
export function appendPdfActions(root,{blob,name,title,primary=false,urls,onError=()=>{}}){
 if(!(blob instanceof Blob)||!blob.size)throw Error('Arquivo PDF vazio.');
 const url=URL.createObjectURL(blob);urls.push(url);
 const make=(tag,text,cls)=>{const e=document.createElement(tag);e.textContent=text;if(cls)e.className=cls;return e};
 const row=make('div','','bv-pdf-file'+(primary?' bv-pdf-primary':''));
 const heading=make('strong',title);const size=blob.size>=1048576?(blob.size/1048576).toFixed(1).replace('.',',')+' MB':Math.max(1,Math.round(blob.size/1024))+' KB';
 row.append(heading,make('small',name+' · '+size,'bv-pdf-meta'));
 const actions=make('div','','bv-pdf-actions');
 const open=make('a','Abrir PDF','btn secondary');open.href=url;open.target='_blank';open.rel='noopener noreferrer';open.setAttribute('aria-label','Abrir '+title);
 const download=make('a','Baixar PDF','btn secondary');download.href=url;download.download=name;download.setAttribute('aria-label','Baixar '+title);
 let file,shareSupported=false;
 try{file=new File([blob],name,{type:'application/pdf'});shareSupported=typeof navigator.share==='function'&&typeof navigator.canShare==='function'&&navigator.canShare({files:[file]});}catch{}
 if(shareSupported){
 const share=make('button','Salvar / compartilhar','btn');share.type='button';share.setAttribute('aria-label','Salvar ou compartilhar '+title);
 share.onclick=async()=>{try{await navigator.share({files:[file]})}catch(e){if(e?.name!=='AbortError')onError('Não foi possível compartilhar. Use Abrir PDF e, no visualizador, Compartilhar → Salvar em Arquivos.')}};actions.append(share);
 }
 actions.append(open,download);row.append(actions);if(primary)root.prepend(row);else root.append(row);
 return row;
}
