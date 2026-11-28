import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ProgressExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf,.commaSeparatedText] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }; self.data = data }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
}
struct ProgressExportView: View {
    @EnvironmentObject var state: AppState
    @State private var days = 30
    @State private var format = "csv"
    @State private var busy = false
    @State private var exporting = false
    @State private var document: ProgressExportDocument?
    var body: some View {
        Form {
            Section { Text(state.t("exportNote")).font(.footnote) }
            Section {
                Picker(state.t("exportPeriod"),selection:$days) { ForEach([7,30,90,365],id:\.self) { Text("\($0) " + state.t("calendarDays")).tag($0) } }.disabled(busy || exporting)
                Picker(state.t("exportFormat"),selection:$format) { Text("CSV").tag("csv"); Text("PDF").tag("pdf") }.pickerStyle(.segmented).disabled(busy || exporting)
                Text(state.t("exportLimits")).font(.caption)
                Button(state.t("createExport")) { prepare() }.disabled(busy || rows.isEmpty)
                if busy { ProgressView() }
                if rows.isEmpty { Text(state.t("noExportRecords")).font(.footnote) }
            }
        }.navigationTitle(state.t("exportProgress"))
            .fileExporter(isPresented:$exporting,document:document,contentType:format == "pdf" ? .pdf:.commaSeparatedText,defaultFilename:"PushOrPull-progress") { result in if case .failure = result { state.message = state.t("unavailable") }; document = nil }
    }
    private var rows: [ProgressExportRow] {
        let now = Date(),start = Calendar.current.date(byAdding:.day,value:-days,to:now)!
        func include(_ date: Date) -> Bool { date >= start && date <= now }
        func number(_ value: Double) -> String { String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),value) }
        var result: [ProgressExportRow] = []
        for record in state.bodyRecords where record.valid && include(record.date) {
            result.append(ProgressExportRow(date:record.date,type:state.t("weight"),name:"",value:number(record.weight),unit:"kg",calories:"",protein:"",carbs:"",fat:""))
            if let waist = record.waist { result.append(ProgressExportRow(date:record.date,type:state.t("waist"),name:"",value:number(waist),unit:"cm",calories:"",protein:"",carbs:"",fat:"")) }
        }
        for log in state.liftLogs where log.valid && include(log.date) {
            for set in log.sets { result.append(ProgressExportRow(date:log.date,type:state.t("exportStrength"),name:state.t(log.exerciseID),value:number(set.kg),unit:"kg × \(set.repetitions)",calories:"",protein:"",carbs:"",fat:"")) }
        }
        for meal in state.mealRecords where meal.valid && include(meal.date) { result.append(ProgressExportRow(date:meal.date,type:state.t("exportMeal"),name:state.t(meal.recipeID),value:"",unit:"",calories:number(meal.calories),protein:number(meal.protein),carbs:"",fat:"")) }
        for entry in state.features.productRecords where entry.valid && include(entry.date) {
            if let value = entry.product.nutrition(grams:entry.grams) { result.append(ProgressExportRow(date:entry.date,type:state.t("barcodeTitle"),name:entry.product.name,value:number(entry.grams),unit:entry.unit ?? "g",calories:number(value.calories),protein:number(value.protein),carbs:number(value.carbs),fat:number(value.fat))) }
        }
        for water in state.waterEntries where water.valid && include(water.date) { result.append(ProgressExportRow(date:water.date,type:state.t("waterTitle"),name:"",value:"\(water.ml)",unit:"mL",calories:"",protein:"",carbs:"",fat:"")) }
        return Array(result.sorted { $0.date > $1.date }.prefix(format == "pdf" ? 2000:5000))
    }
    private func prepare() {
        let records = rows
        let headers = ["exportType","exportDate","exportName","exportValue","exportUnit","exportCalories","protein","carbs","fat"].map(state.t)
        let isPDF = format == "pdf",title = state.t("exportProgress"),page = state.t("exportPage"),rtl = state.resolvedLanguage == "ar"
        busy = true
        Task {
            let data = await Task.detached(priority:.userInitiated) { isPDF ? ProgressPDF.encode(title:title,page:page,headers:headers,rows:records,rtl:rtl):ProgressCSV.encode(headers:headers,rows:records) }.value
            document = ProgressExportDocument(data:data); busy = false; exporting = true
        }
    }
}
enum ProgressPDF {
    static func encode(title: String,page: String,headers: [String],rows: [ProgressExportRow],rtl: Bool) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:595,height:842))
        let paragraph = NSMutableParagraphStyle(); paragraph.alignment = rtl ? .right:.left; paragraph.baseWritingDirection = rtl ? .rightToLeft:.leftToRight
        let body: [NSAttributedString.Key:Any] = [.font:UIFont.systemFont(ofSize:10),.foregroundColor:UIColor.black,.paragraphStyle:paragraph]
        let heading: [NSAttributedString.Key:Any] = [.font:UIFont.boldSystemFont(ofSize:20),.foregroundColor:UIColor.systemOrange,.paragraphStyle:paragraph]
        return renderer.pdfData { context in
            var y: CGFloat = 0,pageNumber = 0
            func newPage() {
                context.beginPage(); pageNumber += 1
                ("PushOrPull · " + title as NSString).draw(in:CGRect(x:35,y:30,width:525,height:55),withAttributes:heading)
                (page + " \(pageNumber)" as NSString).draw(in:CGRect(x:35,y:810,width:525,height:18),withAttributes:body)
                y = 100
            }
            newPage()
            for row in rows {
                let pairs = zip(headers,row.columns).filter { !$0.1.isEmpty }.map { $0.0 + ": " + $0.1 }.joined(separator:" · ")
                let text = pairs as NSString
                let height = ceil(text.boundingRect(with:CGSize(width:525,height:1000),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:body,context:nil).height)+12
                if y + height > 785 { newPage() }
                text.draw(in:CGRect(x:35,y:y,width:525,height:height),withAttributes:body)
                y += height
            }
        }
    }
}
