import type { ReactNode } from "react";
import type { ToolId } from "./toolMeta";
import Calculator from "./tools/Calculator";
import Calendar from "./tools/Calendar";
import Currency from "./tools/Currency";
import QrCodeTool from "./tools/QrCodeTool";
import MergePdf from "./tools/MergePdf";
import ImagesToPdf from "./tools/ImagesToPdf";
import Rename from "./tools/Rename";
import PdfTools from "./tools/PdfTools";
import Archive from "./tools/Archive";
import ImageConvert from "./tools/ImageConvert";
import MarkdownEditor from "./tools/MarkdownEditor";
import Health from "./tools/Health";
import Parcel from "./tools/Parcel";
import VideoDownload from "./tools/VideoDownload";
import VideoCut from "./tools/VideoCut";
import Ocr from "./tools/Ocr";
import SystemInfoView from "./tools/SystemInfo";
import SystemOptimize from "./tools/SystemOptimize";
import IDPhoto from "./tools/IDPhoto";
import Ofd from "./tools/Ofd";
import Meeting from "./tools/Meeting";
import Ebook from "./tools/Ebook";
import ScreenColor from "./tools/ScreenColor";
import Wifi from "./tools/Wifi";

export function renderTool(id: ToolId): ReactNode {
  switch (id) {
    case "calculator":
      return <Calculator />;
    case "calendar":
      return <Calendar />;
    case "currency":
      return <Currency />;
    case "qr":
      return <QrCodeTool />;
    case "mergePdf":
      return <MergePdf />;
    case "pdfTools":
      return <PdfTools />;
    case "imagesToPdf":
      return <ImagesToPdf />;
    case "imageConvert":
      return <ImageConvert />;
    case "archive":
      return <Archive />;
    case "markdown":
      return <MarkdownEditor />;
    case "rename":
      return <Rename />;
    case "health":
      return <Health />;
    case "parcel":
      return <Parcel />;
    case "videoDownload":
      return <VideoDownload />;
    case "videoCut":
      return <VideoCut />;
    case "ocr":
      return <Ocr />;
    case "systemInfo":
      return <SystemInfoView />;
    case "systemOptimize":
      return <SystemOptimize />;
    case "idPhoto":
      return <IDPhoto />;
    case "wifi":
      return <Wifi />;
    case "screenColor":
      return <ScreenColor />;
    case "ofd":
      return <Ofd />;
    case "meeting":
      return <Meeting />;
    case "ebook":
      return <Ebook />;
    default:
      return null;
  }
}
