{ c64g64: the 1541 on a .g64 image. A program is SAVEd to a .d64 through the drive's own DOS, the disk is turned into
  a .g64 whose tracks are shifted by some bits (as a .g64 made from a real disk is: its bytes do not start where the
  drive's do) with a half track and a track without flux, and then:
  - the .g64 loads, its sectors are decoded (the directory) and the drive LOADs the program from it and RUNs it;
  - the drive SAVEs to it: the GCR is written, saved as a .g64 and read back with both programs;
  - a .d64 sector with error 24 (no flux in its data block) does not load.
    c64g64 <roms folder> <scratch folder> }
program c64g64;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Models, Spectrum, C64, C64Disk;

var
  Sp: TSpectrum;
  D, G, G2, E: TD64Image;
  Failures: Integer = 0;
  Scratch: string;
  Bytes, DData: TBytes;
  Dir: string;
  A, B: array[0..255] of Byte;

function ScreenText: string; forward;

procedure Check(Cond: Boolean; const What: string);
var
  J: Integer;
begin
  if Cond then WriteLn('ok    ', What)
  else
  begin
    WriteLn('FAIL  ', What);
    if GetEnvironmentVariable('C64G64_SCREEN') <> '' then
      for J := 0 to 24 do WriteLn('      |', TrimRight(Copy(ScreenText, J * 40 + 1, 40)));
    Inc(Failures);
  end;
end;

procedure Run(Frames: Integer);
var
  I: Integer;
begin
  for I := 1 to Frames do Sp.RunFrame;
end;

function ScreenText: string;
var
  J: Integer;
  C: Byte;
begin
  Result := '';
  for J := 0 to 999 do
  begin
    C := Sp.C64Hw.PeekRam($0400 + J) and $7F;
    if C < 32 then Result := Result + Chr(C + 64) else if C < 64 then Result := Result + Chr(C) else Result := Result + '#';
  end;
end;

{ The drive's error channel printed as ERR <number> <text>... (the program in memory is replaced) }
procedure DriveStatus;
begin
  Sp.C64Hw.TypeText('NEW'#13);
  Run(30);
  Sp.C64Hw.TypeText('10 OPEN1,8,15:INPUT#1,A,B$,C,D:PRINT"ERR";A;B$;C;D:CLOSE1'#13);
  Run(60);
  Sp.C64Hw.TypeText('RUN'#13);
  Run(200);
end;

{ The track's bits turned round by Shift bits }
function Rotated(const T: TGcrTrack; Shift: Integer): TBytes;
var
  N, I, Src: Integer;
begin
  N := Length(T) * 8;
  SetLength(Result, Length(T));
  FillChar(Result[0], Length(Result), 0);
  for I := 0 to N - 1 do
  begin
    Src := (I + Shift) mod N;
    if (T[Src shr 3] shr (7 - (Src and 7))) and 1 <> 0 then
      Result[I shr 3] := Result[I shr 3] or ($80 shr (I and 7));
  end;
end;

{ A .g64 of D: track T at half track (T-1)*2, shifted by T mod 7 + 1 bits; track 1.5 the same as track 1 shifted
  otherwise; track 36 all without flux }
function MakeG64(D: TD64Image): TBytes;
const
  HALVES = 84;
  MAXLEN = 7928;
var
  S: TMemoryStream;
  Hdr: array[0..11] of Byte;
  Offs, Speeds: array[0..HALVES - 1] of LongWord;
  Tracks: array[0..HALVES - 1] of TBytes;
  H, Pos: Integer;
  W: Word;
  Pad: array[0..MAXLEN - 1] of Byte;
begin
  for H := 0 to HALVES - 1 do SetLength(Tracks[H], 0);
  for H := 1 to 35 do Tracks[(H - 1) * 2] := Rotated(D.Gcr[H], H mod 7 + 1);
  Tracks[1] := Rotated(D.Gcr[1], 5);
  SetLength(Tracks[70], 6250);
  FillChar(Tracks[70][0], 6250, 0);
  Hdr[0] := Ord('G'); Hdr[1] := Ord('C'); Hdr[2] := Ord('R'); Hdr[3] := Ord('-');
  Hdr[4] := Ord('1'); Hdr[5] := Ord('5'); Hdr[6] := Ord('4'); Hdr[7] := Ord('1');
  Hdr[8] := 0; Hdr[9] := HALVES; Hdr[10] := MAXLEN and $FF; Hdr[11] := MAXLEN shr 8;
  Pos := 12 + HALVES * 8;
  for H := 0 to HALVES - 1 do
  begin
    Speeds[H] := SpeedZone(H div 2 + 1);
    if Length(Tracks[H]) = 0 then Offs[H] := 0
    else
    begin
      Offs[H] := Pos;
      Inc(Pos, 2 + MAXLEN);
    end;
  end;
  S := TMemoryStream.Create;
  try
    S.WriteBuffer(Hdr, 12);
    S.WriteBuffer(Offs, SizeOf(Offs));
    S.WriteBuffer(Speeds, SizeOf(Speeds));
    FillChar(Pad, SizeOf(Pad), $55);
    for H := 0 to HALVES - 1 do
      if Length(Tracks[H]) > 0 then
      begin
        W := Length(Tracks[H]);
        S.WriteBuffer(W, 2);
        S.WriteBuffer(Tracks[H][0], W);
        S.WriteBuffer(Pad, MAXLEN - W);
      end;
    SetLength(Result, S.Size);
    Move(S.Memory^, Result[0], S.Size);
  finally
    S.Free;
  end;
end;

{ What the head reads in a turn of half track Half of drive 8 (its bytes as the drive's VIA gets them) }
function TurnBytes(Disk: TD64Image; Half: Integer): string;
var
  T: TGcrTrack;
begin
  T := Disk.HalfTrackGcr(Half);
  SetString(Result, PChar(@T[0]), Length(T));
end;

begin
  Scratch := IncludeTrailingPathDelimiter(ParamStr(2));
  ForceDirectories(Scratch);
  Sp := TSpectrum.Create(smC64, ParamStr(1));
  D := TD64Image.Create;
  D.Format('G64 TEST', '64');
  Sp.C64Hw.InsertDisk(0, D);
  Run(150);
  Sp.C64Hw.TypeText('10 PRINT"FROM G64"'#13);
  Run(30);
  Sp.C64Hw.TypeText('SAVE"PROG",8'#13);
  Run(900);
  Check(D.Dirty, 'the program was saved to the .d64');
  DData := Copy(D.Data);

  // The .g64
  Bytes := MakeG64(D);
  G := TD64Image.Create;
  G.LoadFromBytes(Bytes);
  Check(G.IsG64, 'the .g64 is taken as one');
  D.ReadSector(18, 1, A);
  G.ReadSector(18, 1, B);
  Check(CompareMem(@A[0], @B[0], 256), 'its directory is decoded from the shifted GCR');
  Check((Length(G.HalfTrackGcr(1)) > 0) and (Length(G.HalfTrackGcr(3)) = 0), 'a half track is kept, a missing one is none');
  Sp.C64Hw.InsertDisk(0, G);   // (the .d64 goes: freed)
  Sp.Reset(True);
  Run(150);
  Sp.C64Hw.TypeText('LOAD"PROG",8'#13);
  Run(900);
  Sp.C64Hw.TypeText('RUN'#13);
  Run(60);
  Check(Pos('FROM G64', ScreenText) > 0, 'the drive loads the program from the .g64 and it runs');

  // Writing to it
  Sp.C64Hw.TypeText('NEW'#13);
  Run(30);
  Sp.C64Hw.TypeText('10 PRINT"SECOND"'#13);
  Run(30);
  Sp.C64Hw.TypeText('SAVE"PROG2",8'#13);
  Run(900);
  DriveStatus;
  Check(Pos('ERR 0', ScreenText) > 0, 'the drive says OK after the SAVE');
  Check(G.Dirty, 'the drive wrote to the .g64');
  G.SaveToFile(Scratch + 'c64g64.g64');
  G2 := TD64Image.Create;
  G2.LoadFromFile(Scratch + 'c64g64.g64');
  Check(G2.IsG64, 'it is saved as a .g64');
  G2.ReadSector(18, 1, A);
  SetString(Dir, PChar(@A[0]), 256);
  Check((Pos('PROG2', Dir) > 0) and (Pos('PROG'#$A0, Dir) > 0), 'both programs are in the saved .g64''s directory');
  Sp.C64Hw.InsertDisk(0, G2);
  Sp.Reset(True);
  Run(150);
  Sp.C64Hw.TypeText('LOAD"PROG2",8'#13);
  Run(900);
  Sp.C64Hw.TypeText('RUN'#13);
  Run(60);
  Check(Pos('SECOND', ScreenText) > 0, 'the second program loads from the saved .g64');

  // A track without flux: its bytes are zero in the image, the drive reads noise from them
  Check((Length(G2.HalfTrackGcr(70)) > 0) and (TurnBytes(G2, 70) = StringOfChar(#0, Length(G2.HalfTrackGcr(70)))),
    'track 36 has no flux');

  // Error 24 in a .d64: the block of the program's first sector has no flux in the middle, so it does not load
  SetLength(Bytes, Length(DData) + 683);
  Move(DData[0], Bytes[0], Length(DData));
  FillChar(Bytes[Length(DData)], 683, 1);
  // Track 17 sector 0 is where the DOS puts a disk's first file
  Bytes[Length(DData) + 16 * 21] := 6;
  E := TD64Image.Create;
  E.LoadFromBytes(Bytes);
  Check(Pos(#0#0#0#0#0#0#0#0#0#0, TurnBytes(E, 32)) > 0, 'error 24 leaves a stretch without flux in the sector');
  Sp.C64Hw.InsertDisk(0, E);
  Sp.Reset(True);
  Run(150);
  Sp.C64Hw.TypeText('LOAD"PROG",8'#13);
  Run(1500);
  Sp.C64Hw.TypeText('RUN'#13);
  Run(60);
  Check(Pos('FROM G64', ScreenText) = 0, 'a sector with error 24 does not load');
  DriveStatus;
  Check((Pos('ERR 23', ScreenText) > 0) or (Pos('ERR 24', ScreenText) > 0), 'the drive says it could not read it');
  Sp.Free;
  if Failures > 0 then
  begin
    WriteLn(Failures, ' failure(s)');
    Halt(1);
  end;
end.
