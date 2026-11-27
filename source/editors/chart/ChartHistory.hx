package editors.chart;

import chart.ChartData;

/**
	One undoable change. Records only what changed (added / removed / modified
	notes and events, plus section or song settings when those change), so a
	long history stays small in memory.

	Usage:
	```haxe
	var t = history.begin("Move notes");
	t.modifyNote(n);   // before changing n
	n.time += 100;
	history.commit(t); // records the "after" state
	```
**/
class ChartEdit
{
	public var label:String;

	public var addedNotes:Array<ChartNote> = [];
	public var removedNotes:Array<ChartNote> = [];
	public var modNotes:Array<ChartNote> = [];
	public var modNotesBefore:Array<ChartNote> = [];
	public var modNotesAfter:Array<ChartNote> = [];

	public var addedEvents:Array<ChartEvent> = [];
	public var removedEvents:Array<ChartEvent> = [];
	public var modEvents:Array<ChartEvent> = [];
	public var modEventsBefore:Array<ChartEvent> = [];
	public var modEventsAfter:Array<ChartEvent> = [];

	public var sectionsBefore:Array<ChartSection> = null;
	public var sectionsAfter:Array<ChartSection> = null;
	public var metaBefore:ChartMeta = null;
	public var metaAfter:ChartMeta = null;

	var chart:Chart;

	public function new(chart:Chart, label:String)
	{
		this.chart = chart;
		this.label = label;
	}

	public function addNote(n:ChartNote):Void
	{
		chart.notes.push(n);
		var i = removedNotes.indexOf(n);
		if (i >= 0)
			removedNotes.splice(i, 1);
		else
			addedNotes.push(n);
	}

	public function removeNote(n:ChartNote):Void
	{
		if (!chart.notes.remove(n))
			return;
		var i = addedNotes.indexOf(n);
		if (i >= 0)
		{
			addedNotes.splice(i, 1);
			return;
		}
		var m = modNotes.indexOf(n);
		if (m >= 0)
		{
			// restore pre-edit values so undo re-adds the original
			n.copyFrom(modNotesBefore[m]);
			modNotes.splice(m, 1);
			modNotesBefore.splice(m, 1);
		}
		removedNotes.push(n);
	}

	/** Call BEFORE changing a note that already exists in the chart. **/
	public function modifyNote(n:ChartNote):Void
	{
		if (addedNotes.indexOf(n) >= 0 || modNotes.indexOf(n) >= 0)
			return;
		modNotes.push(n);
		modNotesBefore.push(n.clone());
	}

	public function addEvent(e:ChartEvent):Void
	{
		chart.events.push(e);
		var i = removedEvents.indexOf(e);
		if (i >= 0)
			removedEvents.splice(i, 1);
		else
			addedEvents.push(e);
	}

	public function removeEvent(e:ChartEvent):Void
	{
		if (!chart.events.remove(e))
			return;
		var i = addedEvents.indexOf(e);
		if (i >= 0)
		{
			addedEvents.splice(i, 1);
			return;
		}
		var m = modEvents.indexOf(e);
		if (m >= 0)
		{
			e.copyFrom(modEventsBefore[m]);
			modEvents.splice(m, 1);
			modEventsBefore.splice(m, 1);
		}
		removedEvents.push(e);
	}

	public function modifyEvent(e:ChartEvent):Void
	{
		if (addedEvents.indexOf(e) >= 0 || modEvents.indexOf(e) >= 0)
			return;
		modEvents.push(e);
		modEventsBefore.push(e.clone());
	}

	/** Call BEFORE changing sections (length, camera, BPM...). **/
	public function modifySections():Void
	{
		if (sectionsBefore == null)
			sectionsBefore = [for (s in chart.sections) s.clone()];
	}

	/** Call BEFORE changing song settings (BPM, speed, characters...). **/
	public function modifyMeta():Void
	{
		if (metaBefore == null)
			metaBefore = chart.meta.clone();
	}

	public function isEmpty():Bool
	{
		return addedNotes.length == 0 && removedNotes.length == 0 && modNotes.length == 0 && addedEvents.length == 0 && removedEvents.length == 0
			&& modEvents.length == 0 && sectionsBefore == null && metaBefore == null;
	}

	public function finish():Void
	{
		modNotesAfter = [for (n in modNotes) n.clone()];
		modEventsAfter = [for (e in modEvents) e.clone()];
		if (sectionsBefore != null)
			sectionsAfter = [for (s in chart.sections) s.clone()];
		if (metaBefore != null)
			metaAfter = chart.meta.clone();
	}

	public function undo():Void
	{
		for (n in addedNotes)
			chart.notes.remove(n);
		for (n in removedNotes)
			chart.notes.push(n);
		for (i in 0...modNotes.length)
			modNotes[i].copyFrom(modNotesBefore[i]);
		for (e in addedEvents)
			chart.events.remove(e);
		for (e in removedEvents)
			chart.events.push(e);
		for (i in 0...modEvents.length)
			modEvents[i].copyFrom(modEventsBefore[i]);
		if (sectionsBefore != null)
			chart.sections = [for (s in sectionsBefore) s.clone()];
		if (metaBefore != null)
			chart.meta = metaBefore.clone();
		chart.rebuildTiming();
		chart.sortNotes();
		chart.sortEvents();
	}

	public function redo():Void
	{
		for (n in removedNotes)
			chart.notes.remove(n);
		for (n in addedNotes)
			chart.notes.push(n);
		for (i in 0...modNotes.length)
			modNotes[i].copyFrom(modNotesAfter[i]);
		for (e in removedEvents)
			chart.events.remove(e);
		for (e in addedEvents)
			chart.events.push(e);
		for (i in 0...modEvents.length)
			modEvents[i].copyFrom(modEventsAfter[i]);
		if (sectionsAfter != null)
			chart.sections = [for (s in sectionsAfter) s.clone()];
		if (metaAfter != null)
			chart.meta = metaAfter.clone();
		chart.rebuildTiming();
		chart.sortNotes();
		chart.sortEvents();
	}
}

class ChartHistory
{
	public var maxSteps:Int = 400;

	var undoStack:Array<ChartEdit> = [];
	var redoStack:Array<ChartEdit> = [];
	var chart:Chart;

	/** Increases on every change; compared with the value at last save to know if there are unsaved changes. **/
	public var version(default, null):Int = 0;

	public function new(chart:Chart)
	{
		this.chart = chart;
	}

	public function begin(label:String):ChartEdit
		return new ChartEdit(chart, label);

	public function commit(edit:ChartEdit):Void
	{
		if (edit.isEmpty())
			return;
		edit.finish();
		chart.rebuildTiming();
		chart.sortNotes();
		chart.sortEvents();
		undoStack.push(edit);
		if (undoStack.length > maxSteps)
			undoStack.shift();
		redoStack = [];
		version++;
	}

	public function canUndo():Bool
		return undoStack.length > 0;

	public function canRedo():Bool
		return redoStack.length > 0;

	public function undoLabel():String
		return undoStack.length > 0 ? undoStack[undoStack.length - 1].label : null;

	public function redoLabel():String
		return redoStack.length > 0 ? redoStack[redoStack.length - 1].label : null;

	public function undo():String
	{
		if (undoStack.length == 0)
			return null;
		var e = undoStack.pop();
		e.undo();
		redoStack.push(e);
		version++;
		return e.label;
	}

	public function redo():String
	{
		if (redoStack.length == 0)
			return null;
		var e = redoStack.pop();
		e.redo();
		undoStack.push(e);
		version++;
		return e.label;
	}

	/** Most recent actions, newest first (for the history list). **/
	public function recentLabels(count:Int):Array<String>
	{
		var out = [];
		var i = undoStack.length - 1;
		while (i >= 0 && out.length < count)
		{
			out.push(undoStack[i].label);
			i--;
		}
		return out;
	}
}
