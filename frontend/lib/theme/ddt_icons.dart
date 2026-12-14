import 'package:flutter/cupertino.dart';

/// Cupertino (SF Symbols) icons used across the DDT interface.
///
/// Outline glyphs only, so a row of icons shares one weight and one box.
abstract final class DdtIcons {
  DdtIcons._();

  // App sections (navigation rail)
  static const IconData tasks = CupertinoIcons.checkmark_circle_fill;
  static const IconData mail = CupertinoIcons.envelope_fill;
  static const IconData calendar = CupertinoIcons.calendar;
  static const IconData contacts = CupertinoIcons.rectangle_stack_person_crop_fill;
  static const IconData analytics = CupertinoIcons.chart_bar_alt_fill;
  static const IconData grid = CupertinoIcons.square_grid_2x2_fill;
  static const IconData additions = CupertinoIcons.square_grid_3x2;
  static const IconData penToSquare = CupertinoIcons.create;
  static const IconData boards = CupertinoIcons.rectangle_3_offgrid_fill;
  static const IconData moreVertical = CupertinoIcons.ellipsis_vertical;
  static const IconData settings = CupertinoIcons.gear_alt_fill;

  // Common actions
  static const IconData add = CupertinoIcons.plus;
  static const IconData remove = CupertinoIcons.minus;
  static const IconData close = CupertinoIcons.xmark;
  static const IconData closeCircle = CupertinoIcons.xmark_circle;
  static const IconData back = CupertinoIcons.chevron_left;
  static const IconData phone = CupertinoIcons.phone;
  static const IconData briefcase = CupertinoIcons.briefcase;
  static const IconData chevronLeft = CupertinoIcons.chevron_left;
  static const IconData chevronRight = CupertinoIcons.chevron_right;
  static const IconData chevronUp = CupertinoIcons.chevron_up;
  static const IconData chevronDown = CupertinoIcons.chevron_down;
  static const IconData check = CupertinoIcons.checkmark;
  static const IconData checkCircle = CupertinoIcons.checkmark_circle;
  static const IconData question = CupertinoIcons.question;
  static const IconData edit = CupertinoIcons.square_pencil;
  static const IconData search = CupertinoIcons.search;
  static const IconData refresh = CupertinoIcons.arrow_clockwise;
  static const IconData trash = CupertinoIcons.trash;
  static const IconData archive = CupertinoIcons.archivebox;
  static const IconData filter = CupertinoIcons.line_horizontal_3_decrease;
  static const IconData sort = CupertinoIcons.arrow_up_arrow_down;
  static const IconData sliders = CupertinoIcons.slider_horizontal_3;

  // People & notifications
  static const IconData bell = CupertinoIcons.bell;
  static const IconData user = CupertinoIcons.person_fill;
  static const IconData users = CupertinoIcons.person_2;
  static const IconData userCircle = CupertinoIcons.person_crop_circle;
  static const IconData signOut = CupertinoIcons.square_arrow_right;

  // Time & place
  static const IconData clock = CupertinoIcons.clock;
  static const IconData location = CupertinoIcons.location;
  static const IconData calendarDay = CupertinoIcons.calendar_today;
  static const IconData calendarPlus = CupertinoIcons.calendar_badge_plus;
  static const IconData repeat = CupertinoIcons.repeat;

  // Communication
  static const IconData comment = CupertinoIcons.chat_bubble;
  static const IconData inbox = CupertinoIcons.tray;
  static const IconData flag = CupertinoIcons.flag;
  static const IconData pin = CupertinoIcons.pin;
  static const IconData envelopeOpen = CupertinoIcons.envelope_open;
  static const IconData at = CupertinoIcons.at;
  static const IconData subject = CupertinoIcons.textformat;
  static const IconData paperclip = CupertinoIcons.paperclip;
  static const IconData reply = CupertinoIcons.reply;
  static const IconData link = CupertinoIcons.link;
  static const IconData copy = CupertinoIcons.doc_on_doc;
  static const IconData listUl = CupertinoIcons.list_bullet;
  static const IconData listOl = CupertinoIcons.list_number;

  // Navigation & layout
  static const IconData dragHandle = CupertinoIcons.line_horizontal_3;
  static const IconData arrowUp = CupertinoIcons.arrow_up;
  static const IconData arrowDown = CupertinoIcons.arrow_down;
  static const IconData arrowUpRight = CupertinoIcons.arrow_up_right_square;

  // Status & feedback
  static const IconData warning = CupertinoIcons.exclamationmark_triangle;
  static const IconData info = CupertinoIcons.info_circle;
  static const IconData error = CupertinoIcons.exclamationmark_circle;
  static const IconData success = CupertinoIcons.checkmark_circle;

  // Files & folders
  static const IconData folder = CupertinoIcons.folder;
  static const IconData folderOpen = CupertinoIcons.folder_open;
  static const IconData file = CupertinoIcons.doc;
  static const IconData fileLines = CupertinoIcons.doc_text;
  static const IconData filePdf = CupertinoIcons.doc_richtext;
  static const IconData fileImage = CupertinoIcons.photo;
  static const IconData camera = CupertinoIcons.camera;
  static const IconData fileAudio = CupertinoIcons.music_note;
  static const IconData fileVideo = CupertinoIcons.film;
  static const IconData fileZip = CupertinoIcons.square_stack;
  static const IconData fileTable = CupertinoIcons.table;
  static const IconData download = CupertinoIcons.square_arrow_down;
  static const IconData drafts = CupertinoIcons.pencil;
  static const IconData laptop = CupertinoIcons.device_laptop;
  static const IconData mobile = CupertinoIcons.device_phone_portrait;
  static const IconData globe = CupertinoIcons.globe;
  static const IconData book = CupertinoIcons.book;

  // Forms & selection
  static const IconData visibility = CupertinoIcons.eye;
  static const IconData visibilityOff = CupertinoIcons.eye_slash;
  static const IconData lock = CupertinoIcons.lock_fill;
  static const IconData selectAll = CupertinoIcons.square_grid_2x2;
  static const IconData deselect = CupertinoIcons.minus_square;
  static const IconData radioOn = CupertinoIcons.smallcircle_fill_circle;
  static const IconData radioOff = CupertinoIcons.circle;

  // Theme
  static const IconData sun = CupertinoIcons.sun_max;
  static const IconData moon = CupertinoIcons.moon;
}
