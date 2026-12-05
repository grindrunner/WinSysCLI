import re
import os
import sys

def test_labels():
    batch_file = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(__file__))), "winsyscli.bat")
    print(f"Analyzing {batch_file}...")
    
    if not os.path.exists(batch_file):
        print(f"Error: {batch_file} does not exist!")
        sys.exit(1)
        
    with open(batch_file, "r", encoding="utf-8", errors="ignore") as f:
        lines = f.read().splitlines()
        
    labels = set()
    unresolved = []
    
    # 1. Gather all defined labels
    for line in lines:
        clean = line.strip()
        if clean.startswith(":") and not clean.startswith("::"):
            match = re.match(r"^:([a-zA-Z0-9_-]+)", clean)
            if match:
                labels.add(match.group(1).lower())
                
    # 2. Verify all goto/call statements
    for idx, line in enumerate(lines, 1):
        clean = line.strip()
        if clean.startswith("::") or clean.lower().startswith("rem "):
            continue
            
        # Check goto
        gotos = re.findall(r"\bgoto\s+:?([a-zA-Z0-9_-]+)\b", clean, re.IGNORECASE)
        for g in gotos:
            if g.lower() != "eof" and g.lower() not in labels:
                unresolved.append((idx, f"goto :{g}", line))
                
        # Check call
        calls = re.findall(r"\bcall\s+:([a-zA-Z0-9_-]+)\b", clean, re.IGNORECASE)
        for c in calls:
            if c.lower() not in labels:
                unresolved.append((idx, f"call :{c}", line))
                
    if unresolved:
        print("FAIL: Unresolved label references found:")
        for idx, cmd, line in unresolved:
            print(f"  Line {idx}: {cmd} -> {line.strip()}")
        sys.exit(1)
        
    print("PASS: All internal label references are successfully resolved!")
    sys.exit(0)

if __name__ == "__main__":
    test_labels()
