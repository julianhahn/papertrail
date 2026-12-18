extends "res://pulls.gd"

var pr={}
var threads=[]
var checks=[]
var thread_cursor=""
var check_cursor=""
var description=""
var ci=""
var sha=""

func inspect(auth,row):
 pr=row
 threads=[]
 checks=[]
 thread_cursor=""
 check_cursor=""
 description=""
 ci=""
 sha=""
 fetch(auth,"Folder")

func dismiss():
 generation+=1
 pending=false
 pr={}

func request_data():
 var repo=pr.repository.nameWithOwner
 var args={"owner":repo.get_slice("/",0),"repo":repo.get_slice("/",1),"number":int(pr.number)}
 var params="$owner:String!,$repo:String!,$number:Int!"
 var fields="bodyText headRefOid "
 if thread_cursor!="done":
  params+=",$threads:String"
  if thread_cursor!="":args.threads=thread_cursor
  fields+="reviewThreads(first:50,after:$threads){pageInfo{hasNextPage endCursor} nodes{isResolved path line originalLine comments(first:1){totalCount nodes{author{login} bodyText}}}} "
 if check_cursor!="done":
  params+=",$checks:String"
  if check_cursor!="":args.checks=check_cursor
  fields+="commits(last:1){nodes{commit{statusCheckRollup{state contexts(first:100,after:$checks){pageInfo{hasNextPage endCursor} nodes{... on CheckRun{name conclusion} ... on StatusContext{context state}}}}}}}"
 query="query("+params+"){viewer{login} repository(owner:$owner,name:$repo){pullRequest(number:$number){"+fields+"}}}"
 return args

func next_page(connection):
 return connection.pageInfo.endCursor if connection.pageInfo.hasNextPage else "done"

func consume(data):
 var item=data.repository.pullRequest if data.get("repository") else null
 if not item or (sha!="" and sha!=item.headRefOid):
  loaded.emit([],"PR unavailable or changed. Refresh to retry.")
  return
 sha=item.headRefOid
 description=item.bodyText.strip_edges()
 if thread_cursor!="done":
  for thread in item.reviewThreads.nodes:
   if not thread.isResolved:threads.append(thread)
  thread_cursor=next_page(item.reviewThreads)
 if check_cursor!="done":
  var commits=item.commits.nodes
  var rollup=commits[0].commit.statusCheckRollup if not commits.is_empty() else null
  if rollup:
   ci=rollup.state
   for check in rollup.contexts.nodes:
    if check and check.get("conclusion",check.get("state","")) in ["FAILURE","ERROR","TIMED_OUT","CANCELLED","ACTION_REQUIRED","STARTUP_FAILURE","STALE"]:
     checks.append(check.get("name",check.get("context","Check"))+"  /  "+str(check.get("conclusion",check.get("state",""))).to_lower().replace("_"," "))
   check_cursor=next_page(rollup.contexts)
  else:check_cursor="done"
 if thread_cursor!="done" or check_cursor!="done":
  pending=true
  call_deferred("pump")
 else:
  loaded.emit(threads,"")
