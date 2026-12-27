#!/usr/bin/env python3
# Patch libadalang 24.0.0 src/libadalang-project_provider.adb: GPR2 lookup of subunits.
import sys
p = sys.argv[1]
s = open(p).read()
MARK = "ricemath patch: GPR2 subunit lookup"
if MARK in s:
    print("already patched"); sys.exit(0)
old_with = "with GPR2.Project.Unit_Info;\n"
assert s.count(old_with) == 1
s = s.replace(old_with, "with GPR2.Project.Source;\n" + old_with)
old = """               if Unit.Is_Defined then
                  case Kind is
                     when Unit_Specification =>
                        if Unit.Has_Spec then
                           Set (Unit.Spec);
                           return True;
                        end if;
                     when Unit_Body =>
                        if Unit.Has_Body then
                           Set (Unit.Main_Body);
                           return True;
                        end if;
                  end case;
               end if;

               return False;
            end Lookup;
"""
new = """               if Unit.Is_Defined then
                  case Kind is
                     when Unit_Specification =>
                        if Unit.Has_Spec then
                           Set (Unit.Spec);
                           return True;
                        end if;
                     when Unit_Body =>
                        if Unit.Has_Body then
                           Set (Unit.Main_Body);
                           return True;
                        end if;
                  end case;
               end if;

               if Kind = Unit_Body then
                  return Lookup_Subunit (View);
               end if;

               return False;
            end Lookup;

            --------------------
            -- Lookup_Subunit --
            --------------------

            function Lookup_Subunit
              (View : GPR2.Project.View.Object) return Boolean
            is
               --  """ + MARK + """.
               --  GPR2 24 never files a parsed subunit (separate) under its
               --  own unit name, so View.Unit (Unit_Name) is undefined for it.
               --  Runtime subunits with krunched file names (s-dorepr.adb for
               --  System.Double_Real.Product) gave "cannot find s-dorepr.adb".
               --  Look in the Separates of each parent name, longest first,
               --  then by the krunched file name.
               use type GPR2.Optional_Name_Type;
            begin
               for Last in reverse Unit_Name'First + 1 .. Unit_Name'Last loop
                  if Unit_Name (Last) = '.' then
                     declare
                        Parent : constant GPR2.Project.Unit_Info.Object :=
                          View.Unit (Unit_Name (Unit_Name'First .. Last - 1));
                     begin
                        if Parent.Is_Defined then
                           for SUI of Parent.Separates loop
                              declare
                                 Src : constant GPR2.Project.Source.Object :=
                                   View.Source (SUI.Source);
                              begin
                                 if Src.Is_Defined
                                   and then Src.Has_Units
                                   and then Src.Has_Unit_At (SUI.Index)
                                 then
                                    declare
                                       CU : constant GPR2.Unit.Object :=
                                         Src.Unit (SUI.Index);
                                    begin
                                       if GPR2.Optional_Name_Type (CU.Name)
                                            = GPR2.Optional_Name_Type
                                                (Unit_Name)
                                         or else
                                           (CU.Is_Separate
                                            and then
                                              GPR2.Optional_Name_Type
                                                (String (CU.Separate_From)
                                                 & "." & String (CU.Name))
                                              = GPR2.Optional_Name_Type
                                                  (Unit_Name))
                                       then
                                          Set (SUI);
                                          return True;
                                       end if;
                                    end;
                                 end if;
                              end;
                           end loop;
                        end if;
                     end;
                  end if;
               end loop;

               --  GPR2 24 files a runtime subunit under the unit name its
               --  krunched file name gives by the naming scheme (S.Dorepr for
               --  s-dorepr.adb), though the parsed unit name is right
               --  (System.Double_Real.Product). Find the source by the GNAT
               --  krunched file name and check the parsed unit name.

               declare
                  F : constant String :=
                    Libadalang.Unit_Files.File_From_Unit (Name, Kind);
               begin
                  if F'Length > 0 then
                     declare
                        Src : constant GPR2.Project.Source.Object :=
                          View.Source (GPR2.Simple_Name (F));
                     begin
                        if Src.Is_Defined and then Src.Has_Units then
                           for CU of Src.Units loop
                              if GPR2.Optional_Name_Type (CU.Name)
                                   = GPR2.Optional_Name_Type (Unit_Name)
                              then
                                 Set ((Src.Path_Name, CU.Index));
                                 return True;
                              end if;
                           end loop;
                        end if;
                     end;
                  end if;
               end;

               return False;
            end Lookup_Subunit;
"""
assert s.count(old) == 1, "Lookup body not found"
s = s.replace(old, new)
# forward declaration next to Lookup's spec
old_decl = """            function Lookup (View : GPR2.Project.View.Object) return Boolean;
"""
assert s.count(old_decl) == 1, "Lookup spec not found"
s = s.replace(old_decl, old_decl + """
            function Lookup_Subunit
              (View : GPR2.Project.View.Object) return Boolean;
            --  Find Unit_Name as a subunit in the Separates of its parents
""")
open(p, "w").write(s)
print("patched", p)
