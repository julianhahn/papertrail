extends Node
signal loaded(items, error)
const CARD = "id createdAt updatedAt author{login avatarUrl(size:96)} commits(last:1){nodes{commit{statusCheckRollup{state contexts(first:100){nodes{... on CheckRun{name conclusion} ... on StatusContext{context state}} pageInfo{hasNextPage endCursor}}}}}} number title url isDraft repository{nameWithOwner} headRepository{nameWithOwner} headRefName baseRefName"
var missing = []
var members = {}

var worker:=Thread.new()
var http:=HTTPRequest.new()
var pending=false
var source=""
var combined=false
var owner_login=""
var access
var query=""
var cursor=""
var rows=[]
var generation=0
var active=0

func _ready():
 add_child(http)
 http.timeout=20
 http.max_redirects=0
 http.request_completed.connect(receive)

func fetch(auth,mode):
 generation+=1
 access=auth
 owner_login=auth.account
 combined=mode=="All"
 source="My PRs" if combined else mode
 pending=true
 rows=[]
 missing.clear()
 members.clear()
 cursor=""
 pump()

func pump():
 if worker.is_started() or active!=0 or not pending:return
 pending=false
 if owner_login=="" or source=="Local":return
 active=generation
 var variables=request_data()
 dispatch(variables)

func request_data():
 if source == "Stack":
  var args = {}
  var params = []
  var aliases = []
  for i in mini(25, missing.size()):
   var key = "pr" + str(i)
   args[key] = missing.pop_front()
   params.append("$" + key + ":ID!")
   aliases.append(key + ":node(id:$" + key + "){... on PullRequest{" + CARD + " state}}")
  query = "query(" + ",".join(params) + "){viewer{login} " + " ".join(aliases) + "}"
  return args
 var filter="author:@me" if source=="My PRs" else "review-requested:@me"
 var variables={"term":"is:open is:pr "+filter+" sort:created-desc","cursor":cursor if cursor!="" else null}
 query = 'query($term:String!,$cursor:String){viewer{login} search(type:ISSUE,query:$term,first:25,after:$cursor){pageInfo{hasNextPage endCursor} nodes{... on PullRequest{' + CARD + ' stack{id entries(first:100){nodes{position pullRequest{id state}}}}}}}}'

 return variables

func dispatch(variables):
 if access.token()!="":
  var err=http.request("https://api.github.com/graphql",["Authorization: Bearer "+access.token(),"Content-Type: application/json","User-Agent: Papertrail"],HTTPClient.METHOD_POST,JSON.stringify({"query":query,"variables":variables}))
  if err!=OK:finish("")
 elif access.cli=="" or worker.start(run.bind(access.cli,query,variables))!=OK:finish("")

func run(path,q,variables):
 var out=[]
 var args=["api","--hostname","github.com","graphql","-f","query="+q,"--jq","tojson | @base64"]
 for key in variables:
  if variables[key]!=null:args.append_array(["-F" if variables[key] is int else "-f",key+"="+str(variables[key])])
 var status=OS.execute(path,args,out,false,false)

 # Preserve Unicode through the Windows process output code page.
 return Marshalls.base64_to_utf8("".join(out).strip_edges()) if status==0 else ""

func receive(result,status,_headers,body):
 finish(body.get_string_from_utf8() if result==HTTPRequest.RESULT_SUCCESS and status==200 else "")

func finish(raw):
 var id=active
 active=0
 if id!=generation:
  pump()
  return
 var parsed=JSON.parse_string(raw) if raw!="" else null
 if not parsed is Dictionary or parsed.has("errors") or not parsed.get("data") is Dictionary or parsed.data.viewer.login!=owner_login:
  loaded.emit([],"GitHub request failed. Refresh to retry.")
  return
 consume(parsed.data)

func consume(data):
 if source == "Stack":
  for item in data.values():
   if item is Dictionary and item.get("state") == "OPEN" and members.has(item.id):
    item.requested = false
    item.context_only = true
    rows.append(item)
  complete_stacks()
  return
 var result=data.search
 for item in result.nodes:
  if item is Dictionary and item.has("url") and item.url.begins_with("https://github.com/"):
   var stack = item.get("stack")
   if stack:
    for entry in stack.entries.nodes:
     if entry.pullRequest and entry.pullRequest.state == "OPEN":
      members[entry.pullRequest.id] = {"stack_id":stack.id, "position":entry.position}
   item.erase("stack")
   item.requested=source=="Reviews"
   rows.append(item)
 if result.pageInfo.hasNextPage and rows.size()<1000:
  cursor=result.pageInfo.endCursor
  pending=true
  call_deferred("pump")
 elif combined and source=="My PRs":
  source="Reviews"
  cursor=""
  pending=true
  call_deferred("pump")
 else:
  var unique={}
  for r in rows:unique[r.url]=r
  rows = unique.values()
  var known = {}
  for row in rows: known[row.id] = true
  for id in members:
   if not known.has(id): missing.append(id)
  complete_stacks()

func complete_stacks():
 if not missing.is_empty():
  source = "Stack"
  pending = true
  call_deferred("pump")
  return
 for row in rows:
  if members.has(row.id): row.merge(members[row.id])
 loaded.emit(rows,"")

func _process(_delta):
 if worker.is_started() and not worker.is_alive():finish(worker.wait_to_finish())

func _exit_tree():
 if worker.is_started():worker.wait_to_finish()
