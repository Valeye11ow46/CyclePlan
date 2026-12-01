import SwiftUI
import UniformTypeIdentifiers
import Charts
import Foundation
import CryptoKit

struct Step: Codable, Identifiable { var id = UUID(); var minutes: Double = 10; var percent: Double = 65 }
struct Ride: Codable, Identifiable { var id = UUID(); var name = "Endurance"; var date = Date(); var steps = [Step()]; var completed = false; var actualTSS: Double?; var notes = ""; var watts: [Double] = []; var sampleSeconds: Double = 1; var actualMinutes: Double?; var importedKey: String?
 var minutes: Double { steps.reduce(0){$0+$1.minutes} }
 var intensity: Double { guard minutes > 0 else { return 0 }; return pow(steps.reduce(0){$0+$1.minutes*pow($1.percent/100,4)}/minutes,0.25) }
 var tss: Double { actualTSS ?? minutes/60*intensity*intensity*100 }
}
struct Race: Codable, Identifiable { var id = UUID(); var name = ""; var date = Date(); var priority = "A" }
struct Wellness: Codable, Identifiable { var id = UUID(); var date = Date(); var sleep: Double?; var hrv: Double?; var feeling: Double?; var notes = "" }
struct DataStore: Codable { var wellness: [Wellness]?; var ftp = 300.0; var lt1: Double?; var lt2: Double?; var appearance = "System"; var rides: [Ride] = []; var library: [Ride] = []; var races: [Race] = [] }
struct Point: Identifiable { var id: Date; var ctl: Double; var atl: Double; var form: Double }
@main struct CyclePlanApp: App { var body: some Scene { WindowGroup { MainView() } } }
struct MainView: View {
 @State private var wellnessEditing: Wellness?; @State private var wellnessRange = 30
 @State private var pending: Ride?; @State private var candidates: [Ride] = []; @State private var choosing = false
 @State private var data = DataStore(); @State private var tab = "Calendar"; @State private var week = Date(); @State private var editing: Ride?; @State private var importing = false; @State private var message = ""; @State private var showMessage = false; @State private var race = Race(); @State private var addingRace = false
 let cal = Calendar(identifier: .iso8601)
 var lt1: Double { data.lt1 ?? 220 }; var lt2: Double { data.lt2 ?? 280 }
 var file: URL { FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("cycleplan.json") }
 var start: Date { cal.dateInterval(of:.weekOfYear,for:week)!.start }
 var days: [Date] { (0..<7).compactMap{cal.date(byAdding:.day,value:$0,to:start)} }
 var weekly: [Ride] { data.rides.filter { cal.isDate($0.date,equalTo:week,toGranularity:.weekOfYear) } }
 var body: some View { NavigationSplitView { List(["Calendar","Fitness","Annual","Wellness","Library","Power","Races","Settings"],id:\.self,selection:Binding<String?>(get:{tab},set:{tab=$0 ?? "Calendar"})){ item in Label(item,systemImage: icon(item)).tag(item) }.navigationTitle("CyclePlan") } detail: { VStack { switch tab { case "Fitness": fitness; case "Annual": annual; case "Wellness": wellnessDashboard; case "Library": library; case "Power": power; case "Races": races; case "Settings": settings; default: calendar } }.navigationTitle(tab).toolbar { Button { importing = true } label: { Label("Import ride",systemImage:"square.and.arrow.down") }; Button { editing = Ride(date:week) } label: { Label("New workout",systemImage:"plus") } } }
 .preferredColorScheme(data.appearance == "Dark" ? .dark : data.appearance == "Light" ? .light : nil)
 .onAppear { if let bytes = try? Data(contentsOf:file), let saved = try? JSONDecoder().decode(DataStore.self,from:bytes) { data = saved }; if data.lt2 == nil { let old = max(1,data.ftp); for i in data.rides.indices { for j in data.rides[i].steps.indices { data.rides[i].steps[j].percent *= old/280 } }; for i in data.library.indices { for j in data.library[i].steps.indices { data.library[i].steps[j].percent *= old/280 } }; data.lt1=220; data.lt2=280; save() } }
 .onChange(of: data.rides.count) { _ in save() }
 .sheet(item:$wellnessEditing) { entry in WellnessEditor(entry:entry,onSave:{ updated in
 var entries = data.wellness ?? []; entries.removeAll { cal.isDate($0.date,inSameDayAs:updated.date) }; entries.append(updated); data.wellness=entries; save(); wellnessEditing=nil
 },onDelete:{ id in data.wellness?.removeAll{$0.id==id}; save(); wellnessEditing=nil }) }
 .sheet(item:$editing) { ride in Editor(ride:ride,ftp:lt2,lt1:lt1,onSave:{ r in data.rides.removeAll{$0.id == r.id}; data.rides.append(r); save(); editing=nil },onLibrary:{ r in var copy=r; copy.id=UUID(); data.library.append(copy); save() },onDelete:{ id in data.rides.removeAll{$0.id==id}; save(); editing=nil }) }
 .fileImporter(isPresented:$importing,allowedContentTypes:[.xml,.data]) { result in do { let url=try result.get(); let access=url.startAccessingSecurityScopedResource(); defer { if access {url.stopAccessingSecurityScopedResource()} }; let ride=try Importer.read(url,ftp:lt2); matchImport(ride, key: SHA256.hash(data:try Data(contentsOf:url)).map{String(format:"%02x",$0)}.joined()); save() } catch { message=error.localizedDescription; showMessage=true } }
 .confirmationDialog("Match imported ride",isPresented:$choosing,titleVisibility:.visible) { ForEach(candidates){ r in Button(r.name + String(format:" (%.0f min)",r.minutes)){ if let p=pending { attach(p,to:r.id); save() }; pending=nil } }; Button("Import separately"){if let p=pending {data.rides.append(p);save()};pending=nil}; Button("Cancel",role:.cancel){pending=nil} }
 .alert("CyclePlan",isPresented:$showMessage){ Button("OK",role:.cancel){} } message:{Text(message)}
 .sheet(isPresented:$addingRace){ NavigationStack { Form { TextField("Event name",text:$race.name); DatePicker("Date",selection:$race.date,displayedComponents:.date); Picker("Priority",selection:$race.priority){ForEach(["A","B","C"],id:\.self){Text($0)}} }.navigationTitle("Race").toolbar{Button("Save"){data.races.append(race);save();addingRace=false}} } }
 }
 func matchImport(_ ride:Ride,key:String){ var r=ride; r.importedKey=key; if data.rides.contains(where:{$0.importedKey==key}) {message="Already imported";showMessage=true;return}; candidates=data.rides.filter{ !$0.completed && cal.isDate($0.date,inSameDayAs:r.date) }; let close=candidates.filter{abs($0.minutes-r.minutes)<=max(10,$0.minutes*0.25)}; if candidates.count==1 && close.count==1 {attach(r,to:close[0].id)} else if candidates.isEmpty {data.rides.append(r)} else {pending=r;choosing=true} }
 func attach(_ r:Ride,to id:UUID){guard let i=data.rides.firstIndex(where:{$0.id==id}) else{return}; data.rides[i].completed=true;data.rides[i].actualMinutes=r.minutes;data.rides[i].actualTSS=r.watts.isEmpty ? nil:r.tss;data.rides[i].watts=r.watts;data.rides[i].sampleSeconds=r.sampleSeconds;data.rides[i].importedKey=r.importedKey;data.rides[i].notes += "\n"+r.notes }
 func save(){ do { try JSONEncoder().encode(data).write(to:file,options:.atomic) } catch { message=error.localizedDescription;showMessage=true } }
 func icon(_ s:String)->String { ["Wellness":"heart.text.square","Calendar":"calendar","Fitness":"chart.xyaxis.line","Library":"books.vertical","Power":"bolt","Races":"flag.checkered","Settings":"gear"][s] ?? "circle" }
 var calendar: some View { VStack(alignment:.leading) { HStack { Button {week=cal.date(byAdding:.day,value:-7,to:week)!} label:{Image(systemName:"chevron.left")}; Text(start.formatted(date:.abbreviated,time:.omitted)).font(.title2.bold()); Button {week=cal.date(byAdding:.day,value:7,to:week)!} label:{Image(systemName:"chevron.right")}; Spacer(); Button("Today"){week=Date()} }; HStack { Text(String(format:"%.1f hours",weekly.reduce(0){$0+$1.minutes}/60)); Spacer(); Text(String(format:"%.0f TSS",weekly.reduce(0){$0+$1.tss})); Spacer(); Text("\(weekly.count) rides") }.font(.headline).padding(.vertical); ScrollView([.horizontal,.vertical]) { HStack(alignment:.top,spacing:8){ ForEach(days,id:\.self){ day in VStack(alignment:.leading,spacing:8){ Text(day.formatted(.dateTime.weekday(.abbreviated).day())).font(.headline); wellnessCard(day); ForEach(data.rides.filter{cal.isDate($0.date,inSameDayAs:day)}){ r in Button {editing=r} label:{ RideCard(ride:r) }.buttonStyle(.plain) }; ForEach(data.races.filter{cal.isDate($0.date,inSameDayAs:day)}){r in Label(r.name,systemImage:"flag.checkered").foregroundStyle(.orange)}; Button {editing=Ride(date:day)} label:{Label("Add",systemImage:"plus")}; Spacer(minLength:180) }.padding(8).frame(width:145).background(.quaternary, in:RoundedRectangle(cornerRadius:8)) } } } }.padding() }
 func wellnessFor(_ day: Date) -> Wellness? { (data.wellness ?? []).first { cal.isDate($0.date,inSameDayAs:day) } }
 func editWellness(_ day: Date) { wellnessEditing = wellnessFor(day) ?? Wellness(date:day) }
 func wellnessCard(_ day: Date) -> some View {
 Button { editWellness(day) } label: {
 VStack(alignment:.leading,spacing:3) {
 Label("Wellness",systemImage:"heart.text.square").font(.caption.bold())
 if let w = wellnessFor(day) {
 if let v=w.sleep { Text("Sleep: \(v.formatted())/100") }
 if let v=w.hrv { Text("HRV: \(v.formatted()) ms") }
 if let v=w.feeling { Text("Feeling: \(v.formatted())/10") }
 if !w.notes.isEmpty { Text(w.notes).lineLimit(2) }
 } else { Text("Add metrics") }
 }.font(.caption).frame(maxWidth:.infinity,alignment:.leading).padding(6)
 .background(Color.teal.opacity(0.12),in:RoundedRectangle(cornerRadius:6))
 }.buttonStyle(.plain)
 }
 var wellnessEntries: [Wellness] {
 let today=cal.startOfDay(for:Date()); let first=cal.date(byAdding:.day,value:1-wellnessRange,to:today) ?? today
 return (data.wellness ?? []).filter { cal.startOfDay(for:$0.date)>=first && cal.startOfDay(for:$0.date)<=today }.sorted{$0.date<$1.date}
 }
 var wellnessDashboard: some View {
 ScrollView { VStack(alignment:.leading,spacing:20) {
 Button { editWellness(Date()) } label: { Label("Log today's wellness",systemImage:"plus.circle.fill") }.buttonStyle(.borderedProminent)
 Picker("Period",selection:$wellnessRange) { Text("7 days").tag(7); Text("30 days").tag(30); Text("90 days").tag(90); Text("1 year").tag(365) }.pickerStyle(.segmented)
 WellnessChart(title:"Sleep score",unit:"/100",entries:wellnessEntries,keyPath: \.sleep,color:.indigo,maximum:100)
 WellnessChart(title:"HRV",unit:"ms",entries:wellnessEntries,keyPath: \.hrv,color:.pink,maximum:nil)
 WellnessChart(title:"Feeling",unit:"/10",entries:wellnessEntries,keyPath: \.feeling,color:.teal,maximum:10)
 Text("Daily history").font(.headline)
 ForEach(wellnessEntries.reversed()) { entry in
 HStack { Text(entry.date.formatted(date:.abbreviated,time:.omitted)); Spacer(); wellnessCard(entry.date) }
 }
 }.padding() }
 }
 var points: [Point] { let today=cal.startOfDay(for:Date()); let first=min(data.rides.map{cal.startOfDay(for:$0.date)}.min() ?? today,cal.date(byAdding:.day,value:-42,to:today)!); let last=max(data.rides.map{cal.startOfDay(for:$0.date)}.max() ?? today,cal.date(byAdding:.day,value:42,to:today)!); var day=first; var ctl=0.0; var atl=0.0; var result:[Point]=[]; while day<=last && result.count<10000 { let stress=data.rides.filter{cal.isDate($0.date,inSameDayAs:day) && ($0.completed || day>=today)}.reduce(0){$0+$1.tss}; let form=ctl-atl; ctl += (stress-ctl)*(1-exp(-1.0/42)); atl += (stress-atl)*(1-exp(-1.0/7)); result.append(Point(id:day,ctl:ctl,atl:atl,form:form)); day=cal.date(byAdding:.day,value:1,to:day)! }; return result }
 var fitness: some View { ScrollView { VStack(alignment:.leading){ Text("Fitness • Fatigue • Form").font(.title2.bold()); Text("42-day fitness, 7-day fatigue; future values use planned rides. Starts at zero before recorded history.").foregroundStyle(.secondary); Chart { ForEach(points){ p in LineMark(x:.value("Date",p.id),y:.value("Load",p.ctl),series:.value("Series","Fitness")).foregroundStyle(.blue); LineMark(x:.value("Date",p.id),y:.value("Load",p.atl),series:.value("Series","Fatigue")).foregroundStyle(.pink); LineMark(x:.value("Date",p.id),y:.value("Load",p.form),series:.value("Series","Form")).foregroundStyle(.orange) }; RuleMark(x:.value("Today",Date())).lineStyle(StrokeStyle(dash:[4])) }.frame(height:360); Text("Blue: fitness · Pink: fatigue · Orange: form") }.padding() } }
 var annual: some View { let end=cal.dateInterval(of:.month,for:Date())!.start; let months=(0..<12).compactMap{cal.date(byAdding:.month,value:$0-11,to:end)}; return ScrollView { VStack(alignment:.leading,spacing:20){Text("Last 12 calendar months · completed rides").font(.headline); Text("Training hours").font(.title2); Chart(months,id:\.self){m in BarMark(x:.value("Month",m,unit:.month),y:.value("Hours",data.rides.filter{$0.completed && cal.isDate($0.date,equalTo:m,toGranularity:.month)}.reduce(0){$0+($1.actualMinutes ?? $1.minutes)}/60))}.frame(height:260); Text("Training stress (estimated TSS)").font(.title2); Chart(months,id:\.self){m in BarMark(x:.value("Month",m,unit:.month),y:.value("TSS",data.rides.filter{$0.completed && cal.isDate($0.date,equalTo:m,toGranularity:.month)}.reduce(0){$0+$1.tss}))}.frame(height:260) }.padding() } }
 var library: some View { List { ForEach(data.library){ r in HStack{ RideCard(ride:r); Spacer(); Button("Schedule"){var copy=r;copy.id=UUID();copy.date=week;copy.completed=false;editing=copy} }.swipeActions{Button("Delete",role:.destructive){data.library.removeAll{$0.id==r.id};save()}} }; if data.library.isEmpty {Text("Save a workout to your library from the workout editor.")} } }
 var power: some View { List { Text("Best recorded average power from imported samples. Gaps are not interpolated."); ForEach([5,30,60,300,1200,3600],id:\.self){ seconds in let best=data.rides.compactMap{r -> Double? in let n=max(1,Int((Double(seconds)/r.sampleSeconds).rounded())); guard r.watts.count>=n else{return nil}; var sum=r.watts.prefix(n).reduce(0,+); var peak=sum; if r.watts.count>n {for i in n..<r.watts.count {sum += r.watts[i]-r.watts[i-n];peak=max(peak,sum)}};return peak/Double(n)}.max(); HStack{Text("\(seconds) s");Spacer();Text(best.map{String(format:"%.0f W",$0)} ?? "—")} } } }
 var races: some View { List { Button("Add event"){race=Race();addingRace=true}; ForEach(data.races.sorted{$0.date<$1.date}){r in HStack{Text(r.priority).bold();Text(r.name);Spacer();Text(r.date.formatted(date:.abbreviated,time:.omitted));Text("\(cal.dateComponents([.day],from:cal.startOfDay(for:Date()),to:cal.startOfDay(for:r.date)).day ?? 0) days")}.swipeActions{Button("Delete",role:.destructive){data.races.removeAll{$0.id==r.id};save()}}} } }
 var settings: some View { Form { TextField("LT1 (watts)",value:Binding(get:{lt1},set:{data.lt1=$0}),format:.number); TextField("LT2 (watts)",value:Binding(get:{lt2},set:{data.lt2=$0}),format:.number); Picker("Appearance",selection:$data.appearance){ForEach(["System","Light","Dark"],id:\.self){Text($0)}}.onChange(of:data.appearance){_ in save()}; Button("Save settings"){save()}.disabled(lt1<=0 || lt2<=lt1); Section("Power zones"){Text("Z1: below \(Int(lt1*0.75)) W");Text("Z2: to \(Int(lt1)) W");Text("Z3: to \(Int(lt1+(lt2-lt1)*2/3)) W");Text("Z4: to \(Int(lt2)) W");Text("Z5: above LT2")} } }

}
struct RideCard: View { let ride:Ride; var body:some View { VStack(alignment:.leading){ Text(ride.name).font(.subheadline.bold()); Text(String(format:"%.0f min · %.0f TSS",ride.minutes,ride.tss)).font(.caption); GeometryReader{g in HStack(alignment:.bottom,spacing:1){ForEach(ride.steps){s in Rectangle().fill(ride.completed ? Color.green : Color.blue).frame(width:max(1,g.size.width*CGFloat(s.minutes/max(1,ride.minutes))-1),height:min(32,CGFloat(s.percent)/4))}}.frame(maxHeight:.infinity,alignment:.bottom)}.frame(height:32); Text(ride.completed ? "Completed" : "Planned").font(.caption2) }.padding(7).background((ride.completed ? Color.green : Color.blue).opacity(0.15),in:RoundedRectangle(cornerRadius:6)) } }
struct Editor: View { @State var ride:Ride; let ftp:Double; let lt1:Double; let onSave:(Ride)->Void; let onLibrary:(Ride)->Void; let onDelete:(UUID)->Void; @Environment(\.dismiss) var dismiss; @State private var exporting=false; @State private var savedLibrary=false
 var body:some View { NavigationStack { Form { Section("Workout"){TextField("Name",text:$ride.name);DatePicker("Date",selection:$ride.date,displayedComponents:.date);Toggle("Completed",isOn:$ride.completed);TextField("Notes",text:$ride.notes,axis:.vertical);Text(String(format:"%.0f min · IF %.2f · %.0f TSS",ride.minutes,ride.intensity,ride.tss)); if ride.completed {TextField("Actual TSS (optional)",value:$ride.actualTSS,format:.number)} }; Section("Fuelling"){ let carbs=ride.steps.reduce(0.0){$0 + $1.minutes/60 * ($1.percent*ftp/100 <= lt1 ? 45 : 60)}; Text(String(format:"%.0f g carbohydrate total",carbs)); Text("45 g/h easy · 60 g/h above LT1"); if let actual=ride.actualMinutes {Text(String(format:"Actual duration: %.0f min",actual))} }; Section("Intervals"){ForEach($ride.steps){$s in VStack(alignment:.leading){HStack{TextField("Minutes",value:$s.minutes,format:.number).keyboardType(.decimalPad);Text("min");TextField("LT2 %",value:$s.percent,format:.number).keyboardType(.decimalPad);Text("% LT2")};Text("\(Int(max(0,min(10000,ftp*s.percent/100)))) W").font(.caption)}}.onDelete{ride.steps.remove(atOffsets:$0)};Button("Add interval"){ride.steps.append(Step())};Button("Add 5 × 4 min VO2 set"){for _ in 0..<5 {ride.steps.append(Step(minutes:4,percent:115));ride.steps.append(Step(minutes:4,percent:50))}} }; Section {Button(savedLibrary ? "Saved to library" : "Save to library"){onLibrary(ride);savedLibrary=true};Button("Export Zwift ZWO"){exporting=true};Button("Delete workout",role:.destructive){onDelete(ride.id)} } }.navigationTitle("Workout builder").toolbar{ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("Save"){ride.steps=ride.steps.filter{$0.minutes>0 && $0.percent>=0};onSave(ride)}.disabled(ride.name.isEmpty || ride.steps.contains{$0.minutes<=0 || $0.percent<0 || $0.percent>300})}} }.fileExporter(isPresented:$exporting,document:ZWO(ride:ride,ratio:ftp/300),contentType:UTType(filenameExtension:"zwo") ?? .xml,defaultFilename:ride.name+".zwo"){_ in} }
}
struct ZWO: FileDocument { static var readableContentTypes:[UTType]{[.xml]}; var text:String; init(ride:Ride,ratio:Double){let name=ride.name.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;");text="<workout_file><author>CyclePlan</author><name>\(name)</name><sportType>bike</sportType><workout>"+ride.steps.map{"<SteadyState Duration=\"\(Int(max(1,$0.minutes*60)))\" Power=\"\($0.percent/100*ratio)\"/>"}.joined()+"</workout></workout_file>"};init(configuration:ReadConfiguration)throws{text=""};func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper{FileWrapper(regularFileWithContents:Data(text.utf8))} }
struct ImportError: LocalizedError { var errorDescription:String? { "Unsupported or invalid activity file." } }
final class XMLRide: NSObject, XMLParserDelegate { var current=""; var buffer=""; var times:[Date]=[]; var watts:[Double]=[]; var total:Double=0; let iso=ISO8601DateFormatter(); func parser(_ parser:XMLParser,didStartElement elementName:String,namespaceURI:String?,qualifiedName:String?,attributes:[String:String]){current=elementName.lowercased().components(separatedBy:":").last ?? "";buffer=""};func parser(_ parser:XMLParser,foundCharacters string:String){buffer+=string};func parser(_ parser:XMLParser,didEndElement elementName:String,namespaceURI:String?,qualifiedName:String?){let key=elementName.lowercased().components(separatedBy:":").last;let v=buffer.trimmingCharacters(in:.whitespacesAndNewlines);if key=="time",let t=iso.date(from:v){times.append(t)};if key=="watts" || key=="power",let w=Double(v){watts.append(w)};if key=="totaltimeseconds",let s=Double(v){total+=s};buffer=""} }
struct Importer { static func read(_ url:URL,ftp:Double)throws->Ride { let bytes=try Data(contentsOf:url); if url.pathExtension.lowercased()=="fit" {return try fit(bytes,name:url.deletingPathExtension().lastPathComponent,ftp:ftp)};let delegate=XMLRide();let parser=XMLParser(data:bytes);parser.delegate=delegate;guard parser.parse(), !delegate.times.isEmpty || delegate.total>0 else{throw ImportError()};let duration=delegate.total>0 ? delegate.total : (delegate.times.max() ?? Date()).timeIntervalSince(delegate.times.min() ?? Date());return make(name:url.deletingPathExtension().lastPathComponent,date:delegate.times.min() ?? Date(),duration:duration,watts:delegate.watts,ftp:ftp) }
 static func make(name:String,date:Date,duration:Double,watts:[Double],ftp:Double)->Ride { let avg=watts.isEmpty ? 0 : watts.reduce(0,+)/Double(watts.count);let sample=watts.count>1 ? max(1,duration/Double(watts.count-1)):1;return Ride(name:name,date:date,steps:[Step(minutes:max(0,duration/60),percent:avg/max(1,ftp)*100)],completed:true,notes:watts.isEmpty ? "Imported without power; enter actual TSS manually." : "Imported; stress estimated from average power, not normalized power.",watts:watts,sampleSeconds:sample) }
 struct Field {var number:Int;var size:Int};struct Definition {var global:Int;var little:Bool;var fields:[Field];var extra:Int}
 static func fit(_ data:Data,name:String,ftp:Double)throws->Ride {let b=Array(data);guard b.count>=14, b[8...11].elementsEqual([46,70,73,84]) else{throw ImportError()};func number(_ p:Int,_ n:Int,_ little:Bool)->Int {guard n<=4,p>=0,p+n<=b.count else{return 0};return (0..<n).reduce(0){$0 | (Int(b[p+$1]) << (8*(little ? $1:n-1-$1)))}};let header=Int(b[0]);let end=header+number(4,4,true);guard header>=12,end<=b.count else{throw ImportError()};var i=header;var defs:[Int:Definition]=[:];var watts:[Double]=[];var first:Int?;var last:Int?;var duration=0.0;while i<end {let h=Int(b[i]);i+=1;let compressed=h&128 != 0;let local=compressed ? (h>>5)&3 : h&15;if !compressed && h&64 != 0 {guard i+5<=end else{throw ImportError()};let little=b[i+1]==0;let global=number(i+2,2,little);let count=Int(b[i+4]);i+=5;var fields:[Field]=[];for _ in 0..<count{guard i+3<=end else{throw ImportError()};fields.append(Field(number:Int(b[i]),size:Int(b[i+1])));i+=3};var extra=0;if h&32 != 0 {guard i<end else{throw ImportError()};let n=Int(b[i]);i+=1;for _ in 0..<n{guard i+3<=end else{throw ImportError()};extra+=Int(b[i+1]);i+=3}};defs[local]=Definition(global:global,little:little,fields:fields,extra:extra)}else{guard let d=defs[local] else{throw ImportError()};var values:[Int:Int]=[:];for f in d.fields{if compressed && f.number==253 {continue};guard i+f.size<=end else{throw ImportError()};values[f.number]=number(i,f.size,d.little);i+=f.size};i+=d.extra;guard i<=end else{throw ImportError()};if d.global==20 {if let w=values[7],w<65535 {watts.append(Double(w))};if let t=values[253],t<4294967295{first=min(first ?? t,t);last=max(last ?? t,t)}};if d.global==18,let t=values[8],t<4294967295{duration+=Double(t)/1000;if first==nil{first=values[2]}} }};if duration==0{duration=Double((last ?? 0)-(first ?? 0))};guard duration>0 || !watts.isEmpty else{throw ImportError()};return make(name:name,date:first.map{Date(timeIntervalSince1970:Double($0)+631065600)} ?? Date(),duration:duration,watts:watts,ftp:ftp) }
}

struct WellnessChart: View {
 let title:String; let unit:String; let entries:[Wellness]; let keyPath:KeyPath<Wellness,Double?>; let color:Color; let maximum:Double?
 var values:[Wellness] { entries.filter{$0[keyPath:keyPath] != nil} }
 var body:some View {
 VStack(alignment:.leading) {
 Text(title).font(.headline)
 if values.isEmpty { Text("No entries in this period").foregroundStyle(.secondary) }
 else {
 let mean=values.compactMap{$0[keyPath:keyPath]}.reduce(0,+)/Double(values.count)
 Text(String(format:"Average: %.1f",mean)+" "+unit).foregroundStyle(.secondary)
 Chart(values) { entry in
 if let value=entry[keyPath:keyPath] {
 LineMark(x:.value("Date",entry.date),y:.value(title,value)).foregroundStyle(color)
 PointMark(x:.value("Date",entry.date),y:.value(title,value)).foregroundStyle(color)
 }
 }.chartYScale(domain:0...(maximum ?? max(1,(values.compactMap{$0[keyPath:keyPath]}.max() ?? 1)*1.1))).frame(height:160)
 }
 }.padding().frame(maxWidth:.infinity,alignment:.leading).background(.quaternary,in:RoundedRectangle(cornerRadius:12))
 }
}
struct WellnessEditor: View {
 @State var entry:Wellness
 let onSave:(Wellness)->Void; let onDelete:(UUID)->Void
 @Environment(\.dismiss) private var dismiss
 var valid:Bool {
 let sleepOK=entry.sleep.map{$0.isFinite && $0>=0 && $0<=100} ?? true
 let hrvOK=entry.hrv.map{$0.isFinite && $0>0} ?? true
 let feelingOK=entry.feeling.map{$0.isFinite && $0>=1 && $0<=10 && $0.rounded()==$0} ?? true
 return sleepOK && hrvOK && feelingOK
 }
 var body:some View {
 NavigationStack { Form {
 Section { Text(entry.date.formatted(date:.complete,time:.omitted)) }
 Section("Recovery metrics") {
 TextField("Sleep score (0–100)",value:$entry.sleep,format:.number).keyboardType(.decimalPad)
 TextField("HRV (ms)",value:$entry.hrv,format:.number).keyboardType(.decimalPad)
 TextField("Feeling (1–10)",value:$entry.feeling,format:.number).keyboardType(.numberPad)
 Text("Leave any metric blank if unavailable. Feeling: 1 = very poor, 10 = excellent.").font(.caption).foregroundStyle(.secondary)
 }
 Section("Notes") { TextField("How are you feeling?",text:$entry.notes,axis:.vertical) }
 Section { Button("Delete entry",role:.destructive){onDelete(entry.id)} }
 }.navigationTitle("Daily wellness").toolbar {
 ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
 ToolbarItem(placement:.confirmationAction){Button("Save"){onSave(entry)}.disabled(!valid)}
 } }
 }
}
