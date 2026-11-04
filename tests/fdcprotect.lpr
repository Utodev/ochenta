{ fdcprotect: the uPD765 (+3 and CPC) on what the protected disks in extended DSK images have, without and with
  timing: deleted data read with SK=0 (end of cylinder at EOT, as AMSDOS needs) and skipped with SK=1, weak sectors
  (a copy a read), several sectors with the same ID, the N of the ID compared, wrong and bad cylinder, Read Track in
  the order of the track, Read ID round the track, and the overrun of a long sector read only in part.
    fdcprotect }
program fdcprotect;

{$mode objfpc}{$H+}

uses
  SysUtils, DSK, FDC765;

var
  F: TUPD765;
  D: TDiskImage;
  Now: Int64;
  Res: array[0..6] of Byte;
  Got: TBytes;
  Failures: Integer = 0;
  Timed: Boolean;

procedure Check(Cond: Boolean; const What: string);
var
  Mode: string;
begin
  if Timed then Mode := ' (timed)' else Mode := '';
  if Cond then WriteLn('ok    ', What, Mode)
  else
  begin
    WriteLn('FAIL  ', What, Mode, Format('  [ST0 %.2x ST1 %.2x ST2 %.2x C %d H %d R %.2x N %d, %d bytes]',
      [Res[0], Res[1], Res[2], Res[3], Res[4], Res[5], Res[6], Length(Got)]));
    Inc(Failures);
  end;
end;

procedure Tick(T: Int64);
begin
  Inc(Now, T);
  F.SetTime(Now);
end;

function Status: Byte;
begin
  Tick(16);
  Result := F.ReadStatus;
end;

procedure Send(const Bytes: array of Byte);
var
  I: Integer;
begin
  for I := 0 to High(Bytes) do
  begin
    while (Status and $C0) <> $80 do ;
    F.WriteData(Bytes[I]);
  end;
end;

{ Read the execution phase's bytes (all of them, or only the first Take and then wait) and the result }
procedure Execute(Take: Integer = -1);
var
  S: Byte;
  Guard: Int64;
begin
  SetLength(Got, 0);
  Guard := 0;
  repeat
    S := Status;
    Inc(Guard);
    if Guard > 50000000 then Break;
    if (S and $80) = 0 then Continue;
    if (S and $20) <> 0 then
    begin
      if (Take < 0) or (Length(Got) < Take) then
      begin
        SetLength(Got, Length(Got) + 1);
        Got[High(Got)] := F.ReadData;
      end;
    end
    else Break;
  until False;
  FillChar(Res, SizeOf(Res), 0);
  for S := 0 to 6 do
  begin
    while (Status and $C0) <> $C0 do
      if (F.ReadStatus and $10) = 0 then Exit;
    Res[S] := F.ReadData;
  end;
end;

procedure ReadData(Op, C, H, R, N, EOT: Byte; Take: Integer = -1);
begin
  Send([Op, 0, C, H, R, N, EOT, $2A, $FF]);
  Execute(Take);
end;

procedure Seek(Cyl: Byte);
begin
  Send([$0F, 0, Cyl]);
  Tick(F.ClockHz div 10);
  Send([$08]);
  while (Status and $C0) <> $C0 do ;
  F.ReadData;
  F.ReadData;
end;

function ReadID: Byte;
begin
  Send([$4A, 0]);
  Execute;
  Result := Res[5];
end;

procedure MakeDisk;
var
  T: PTrack;
  I: Integer;
begin
  D := TDiskImage.Create;
  D.CreateBlank(4, 1);
  // Track 0: a normal sector, a deleted one, a normal one
  D.FormatTrack(0, 0, [0, 0, 1, 2, 0, 0, 2, 2, 0, 0, 3, 2], 3, 2, $2A, $E5);
  T := D.Track(0, 0);
  T^.Sectors[1].ST2 := $40;
  for I := 0 to 2 do FillChar(T^.Sectors[I].Data[0], 512, I + 1);
  // Track 1: a weak sector (two copies), two sectors with the same ID (different data), one with N=3 in its ID,
  // one whose cylinder is 5 and one whose cylinder is FF
  D.FormatTrack(1, 0, [1, 0, $41, 2, 1, 0, $42, 2, 1, 0, $43, 2, 1, 0, $42, 2, 1, 0, $44, 3, 5, 0, $45, 2, $FF, 0, $46, 2],
    7, 2, $2A, $E5);
  T := D.Track(1, 0);
  SetLength(T^.Sectors[0].Data, 1024);
  FillChar(T^.Sectors[0].Data[0], 512, $AA);
  FillChar(T^.Sectors[0].Data[512], 512, $55);
  T^.Sectors[0].ST1 := $20; T^.Sectors[0].ST2 := $20;
  FillChar(T^.Sectors[1].Data[0], 512, $11);
  FillChar(T^.Sectors[3].Data[0], 512, $22);
  SetLength(T^.Sectors[4].Data, 1024);
  // Track 2: a long sector (N=6, 6200 bytes kept), as Hexagon's and Speedlock's
  D.FormatTrack(2, 0, [2, 0, 1, 6], 1, 6, $4E, $E5);
  T := D.Track(2, 0);
  SetLength(T^.Sectors[0].Data, 6200);
  T^.Sectors[0].ST1 := $20; T^.Sectors[0].ST2 := $60;
end;

procedure RunAll;
var
  First: Byte;
  Ids: string;
  I: Integer;
begin
  F := TUPD765.Create;
  F.Timed := Timed;
  F.ClockHz := 4000000;
  Now := 0;
  MakeDisk;
  F.InsertDisk(0, D);
  Seek(0);

  // Deleted data
  ReadData($46, 0, 0, 2, 2, 2);
  Check((Res[0] and $C0 = $40) and (Res[1] = $80) and (Res[2] = $40) and (Length(Got) = 512) and (Got[0] = 2),
    'Read Data of a deleted sector at EOT: its data, CM and end of cylinder');
  ReadData($46, 0, 0, 2, 2, 3);
  Check((Res[1] = $00) and (Res[2] = $40) and (Res[5] = 2) and (Length(Got) = 512),
    'Read Data of a deleted sector before EOT: it ends after it with CM');
  ReadData($66, 0, 0, 1, 2, 3);
  Check((Length(Got) = 1024) and (Got[0] = 1) and (Got[512] = 3) and (Res[1] = $80),
    'Read Data with SK=1 skips the deleted sector');
  ReadData($4C, 0, 0, 2, 2, 2);
  Check((Res[2] and $40 = 0) and (Res[1] = $80) and (Got[0] = 2), 'Read Deleted Data of a deleted sector');

  Seek(1);
  // Weak sector
  ReadData($46, 1, 0, $41, 2, $41);
  First := Got[0];
  ReadData($46, 1, 0, $41, 2, $41);
  Check((First <> Got[0]) and (Res[1] and $20 <> 0) and (Res[2] and $20 <> 0), 'a weak sector gives another copy a read, with its CRC error');
  // The same ID twice
  ReadData($46, 1, 0, $42, 2, $42);
  First := Got[0];
  ReadData($46, 1, 0, $42, 2, $42);
  Check(((First = $11) and (Got[0] = $22)) or ((First = $22) and (Got[0] = $11)), 'two sectors with the same ID are read in turn');
  // N compared
  ReadData($46, 1, 0, $44, 2, $44);
  Check((Res[0] and $C0 = $40) and (Res[1] and $04 <> 0), 'a sector whose ID has another N is not found');
  ReadData($46, 1, 0, $44, 3, $44);
  Check((Res[1] = $80) and (Length(Got) = 1024), 'with its N it is');
  // Wrong and bad cylinder
  ReadData($46, 1, 0, $45, 2, $45);
  Check((Res[1] and $04 <> 0) and (Res[2] and $10 <> 0) and (Res[2] and $02 = 0), 'a sector of another cylinder: no data, wrong cylinder');
  ReadData($46, 1, 0, $46, 2, $46);
  Check((Res[2] and $12 = $12), 'a sector of cylinder FF: bad cylinder too');
  // Read Track
  Send([$42, 0, 1, 0, $41, 2, 3, $2A, $FF]);
  Execute;
  Check((Length(Got) = 3 * 512) and (Got[512] = $11) and (Got[1024] = $E5) and (Res[1] and $04 = 0) and
    (Res[1] and $80 <> 0), 'Read Track reads the sectors in the order of the track');
  Send([$42, 0, 1, 0, $50, 2, 3, $2A, $FF]);
  Execute;
  Check((Length(Got) = 3 * 512) and (Got[512] = $11) and (Res[1] and $04 <> 0),
    'Read Track goes on through sectors with other IDs (no data)');
  // Read ID round the track
  Ids := '';
  for I := 1 to 7 do Ids := Ids + Chr(ReadID);
  Check((Pos(#$41, Ids) > 0) and (Pos(#$43, Ids) > 0) and (Pos(#$44, Ids) > 0) and (Pos(#$46, Ids) > 0),
    'Read ID goes round the track');

  // Overrun: a long sector read in part
  Seek(2);
  ReadData($46, 2, 0, 1, 6, 1, $70);
  Check((Length(Got) = $70) and (Res[0] and $C0 = $40) and (Res[1] and $10 <> 0), 'a sector read in part ends with overrun');
  ReadData($46, 2, 0, 1, 6, 1);
  Check((Length(Got) = 8192) and (Res[1] and $10 = 0) and (Res[1] and $20 <> 0), 'read all of it, a CRC error and no overrun');
  F.Free;
end;

begin
  Timed := False;
  RunAll;
  Timed := True;
  RunAll;
  if Failures > 0 then
  begin
    WriteLn(Failures, ' failure(s)');
    Halt(1);
  end;
end.
