" Check the real generated file in the workspace editor, without user plugins.
let crates = json_decode(join(getline(1, '$'), "\n")).crates
for name in ['core', 'kernel', 'rust_minimal']
  if empty(filter(copy(crates), 'v:val.display_name ==# name && filereadable(v:val.root_module)'))
    cquit 1
  endif
endfor
qa!
