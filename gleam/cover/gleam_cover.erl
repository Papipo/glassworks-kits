%% Which lines of a Gleam package's own source its tests ran: Erlang's `cover`
%% over the package's beams, written as one JSON document when unitest ends
%% the VM. gleam 1.19.2 writes each expression's `.gleam` line into the
%% abstract code, so cover's lines are the source's (spike S68).
%%
%% `gleam-cover` starts it in `gleam test`'s BEAM, before the test entry, with
%% `ERL_AFLAGS="-pa DIR -s gleam_cover start"`. DIR holds this module and
%% `package.json`, gleam's own account of `gleam.toml`; GLEAM_COVER_OUT names
%% the file to write. Paths are relative to the package's folder, where
%% `gleam test` runs.
-module(gleam_cover).
-export([start/0, halt/1]).

%% ERL_AFLAGS reaches every BEAM `gleam test` starts, its compiler's too,
%% which has no unitest on its path and would end at boot here (S68,
%% `q1_hook_without_its_guard`): the hook does nothing in it.
start() ->
    case code:which(unitest) of
        non_existing -> ok;
        _ ->
            {ok, _} = cover:start(),
            Measured = lists:map(fun({Module, Beam, File}) ->
                {ok, Module} = cover:compile_beam(Beam),
                {Module, File}
            end, sources()),
            persistent_term:put(gleam_cover, Measured),
            patch_halt(),
            ok
    end.

%% {Module, Beam, SourceFile} of each module of the package whose source is
%% not under test/. `package@@main` is gleam's own entry module, not source.
sources() ->
    Here = filename:dirname(code:which(?MODULE)),
    {ok, Information} = file:read_file(filename:join(Here, "package.json")),
    #{<<"gleam.toml">> := #{<<"name">> := Name}} = json:decode(Information),
    Package = binary_to_list(Name),
    Beams = filelib:wildcard("build/dev/erlang/" ++ Package ++ "/ebin/*.beam"),
    [{list_to_atom(filename:basename(Beam, ".beam")), Beam, File}
     || Beam <- lists:sort(Beams),
        not lists:prefix(Package ++ "@@", filename:basename(Beam)),
        File <- [source(Beam)],
        not lists:prefix("test/", File)].

%% A module's source file, by its `-file`.
source(Beam) ->
    {ok, {_, [{abstract_code, {_, Forms}}]}} = beam_lib:chunks(Beam, [abstract_code]),
    [File | _] = [F || {attribute, _, file, {F, _}} <- Forms],
    native(File).

%% gleam compiles a native `.erl` from a copy in its build folder, so its
%% `-file` is that copy's path: the file of that name under src/ or test/
%% is its source.
native(File) ->
    case filename:extension(File) of
        ".erl" ->
            Base = filename:basename(File),
            case {filelib:wildcard("src/**/" ++ Base), filelib:wildcard("test/**/" ++ Base)} of
                {[Source | _], _} -> Source;
                {[], [Test | _]} -> Test
            end;
        _ -> File
    end.

%% unitest ends the VM itself, and cover's data dies with it: unitest is
%% loaded again with every erlang:halt(X) turned into gleam_cover:halt(X).
patch_halt() ->
    {ok, {_, [{abstract_code, {_, Forms}}]}} = beam_lib:chunks(code:which(unitest), [abstract_code]),
    {ok, unitest, Binary} = compile:forms([rewrite(Form) || Form <- Forms], [binary]),
    {module, unitest} = code:load_binary(unitest, "gleam-cover-patched", Binary).

rewrite({call, A, {remote, B, {atom, C, erlang}, {atom, D, halt}}, Arguments}) ->
    {call, A, {remote, B, {atom, C, gleam_cover}, {atom, D, halt}}, [rewrite(X) || X <- Arguments]};
rewrite(T) when is_tuple(T) -> list_to_tuple([rewrite(X) || X <- tuple_to_list(T)]);
rewrite(L) when is_list(L) -> [rewrite(X) || X <- L];
rewrite(X) -> X.

%% Writes the document, then ends the VM as unitest asked.
halt(Status) ->
    Modules = [lines(Module, File) || {Module, File} <- persistent_term:get(gleam_cover)],
    Document = #{<<"exit">> => Status, <<"modules">> => Modules},
    ok = file:write_file(os:getenv("GLEAM_COVER_OUT"), [json:encode(Document), $\n]),
    erlang:halt(Status).

%% A module's lines that carry code (cover counts expressions: a call spread
%% over many lines is one line, and types, constants and imports are none),
%% and those of them that ran at least once.
lines(Module, File) ->
    {ok, Calls} = cover:analyse(Module, calls, line),
    #{<<"file">> => list_to_binary(File),
      <<"lines_with_code">> => [Line || {{_, Line}, _} <- Calls, Line > 0],
      <<"lines_executed">> => [Line || {{_, Line}, Count} <- Calls, Line > 0, Count > 0]}.
