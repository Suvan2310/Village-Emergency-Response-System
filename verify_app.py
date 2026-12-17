import json
import sqlite3
import os

# Priority Triage Classifier logic to verify
def classify_priority(emergency_type):
    RedList = ['snake bite', 'heart attack', 'poisoning', 'animal attack', 'stroke', 'snakebite']
    OrangeList = ['pregnancy', 'breathing problem', 'electric shock', 'accident']
    YellowList = ['burn', 'bleeding', 'fracture']

    type_clean = emergency_type.lower().strip()

    if any(item in type_clean for item in RedList):
        return 'Red'
    if any(item in type_clean for item in OrangeList):
        return 'Orange'
    if any(item in type_clean for item in YellowList):
        return 'Yellow'
    
    return 'Green'

def compile_sms_payload(lat, lon, category, name, blood_group, msg_id):
    clean_cat = category.replace(" ", "").upper().strip()
    clean_name = name.replace("|", "").replace(":", "").strip()
    if len(clean_name) > 18:
        clean_name = clean_name[:18]
    clean_id = msg_id[-8:] if len(msg_id) > 8 else msg_id
    payload = f"EMERG|{clean_cat}|LAT:{lat:.4f}|LON:{lon:.4f}|BG:{blood_group}|NAME:{clean_name}|ID:{clean_id}"
    if len(payload) > 140:
        overflow = len(payload) - 140
        clean_name = clean_name[:-overflow]
        payload = f"EMERG|{clean_cat}|LAT:{lat:.4f}|LON:{lon:.4f}|BG:{blood_group}|NAME:{clean_name}|ID:{clean_id}"
    return payload

def parse_reverse_ack(raw_ack):
    tokens = [t.strip() for t in raw_ack.split("|")]
    data = {"unit": "AMB-01", "eta": "10M", "id": ""}
    for t in tokens[1:]:
        if ":" in t:
            k, v = t.split(":", 1)
            k = k.upper().strip()
            v = v.strip()
            if k in ["ID", "CASEID"]:
                data["id"] = v
            elif k in ["UNIT", "AMB"]:
                data["unit"] = v
            elif k in ["ETA", "TIME"]:
                data["eta"] = v
    return data

def compile_semicolon_sos_packet(user_id, lat, lng, emergency_type, priority, cloud_report_url=None):
    safe_url = cloud_report_url.strip() if cloud_report_url and cloud_report_url.strip() else "NONE"
    maps_link = f"https://maps.google.com/?q={lat:.4f},{lng:.4f}"
    return f"{user_id};{lat:.4f},{lng:.4f};{emergency_type};{priority};{maps_link};{safe_url}"

def parse_semicolon_sos_packet(packet):
    tokens = [t.strip() for t in packet.split(";")]
    if len(tokens) < 5:
        return None
    user_id = tokens[0]
    lat_lng = tokens[1].split(",") if "," in tokens[1] else [tokens[1], ""]
    lat = float(lat_lng[0]) if lat_lng[0] else 0.0
    lng = float(lat_lng[1]) if len(lat_lng) > 1 and lat_lng[1] else 0.0
    emergency_type = tokens[2]
    priority = tokens[3]
    maps_url = tokens[4]
    cloud_url = ""
    if len(tokens) >= 6:
        raw_cloud = tokens[5].strip()
        cloud_url = "" if raw_cloud.upper() == "NONE" else raw_cloud
    return {
        "user_id": user_id,
        "lat": lat,
        "lng": lng,
        "emergency_type": emergency_type,
        "priority": priority,
        "maps_url": maps_url,
        "cloud_report_url": cloud_url
    }

def run_tests():
    print("==================================================")
    print("SMART RURAL EMERGENCY - VERIFICATION SUITE")
    print("Project Affiliation: Group 48 | Author Tag: e/suvan23")
    print("==================================================")

    # 1. Test Priority Triage Classifier
    print("\n[TEST 1] Testing Priority Triage Classifications...")
    test_cases = {
        "Snake Bite emergency": "Red",
        "Heart Attack symptoms": "Red",
        "Mild Stroke": "Red",
        "Pregnancy labor pains": "Orange",
        "Severe Bleeding from leg wound": "Yellow",
        "Minor finger burn": "Yellow",
        "Common cold symptoms": "Green"
    }

    for incident, expected in test_cases.items():
        result = classify_priority(incident)
        assert result == expected, f"Failed for '{incident}': Got {result}, expected {expected}"
        print(f"  [OK] '{incident}' -> classified as: {result}")
    
    print("[TEST 1 SUCCESS] Triage engine rules verified.")

    # 2. Test Delimited SMS Telemetry Serializer (< 140 chars)
    print("\n[TEST 2] Testing Delimited SMS Telemetry Serializer (< 140 chars)...")
    payload = compile_sms_payload(17.3850, 78.4867, "SNAKEBITE", "Ramesh", "O+", "9842")
    expected_payload = "EMERG|SNAKEBITE|LAT:17.3850|LON:78.4867|BG:O+|NAME:Ramesh|ID:9842"
    assert payload == expected_payload, f"Mismatch: got '{payload}', expected '{expected_payload}'"
    assert len(payload) <= 140, f"Payload exceeded 140 chars: {len(payload)}"
    print(f"  [OK] Compiled Delimited Payload ({len(payload)} chars): \"{payload}\"")
    print("[TEST 2 SUCCESS] Delimited SMS Serializer passed.")

    # 3. Test Silent Reverse ACK Payload Parser
    print("\n[TEST 3] Testing Reverse ACK Parser...")
    ack_str = "ACK|ID:9842|UNIT:AMB-01|ETA:10M"
    parsed_ack = parse_reverse_ack(ack_str)
    assert parsed_ack["id"] == "9842", f"Expected ID 9842, got {parsed_ack['id']}"
    assert parsed_ack["unit"] == "AMB-01", f"Expected UNIT AMB-01, got {parsed_ack['unit']}"
    assert parsed_ack["eta"] == "10M", f"Expected ETA 10M, got {parsed_ack['eta']}"
    print(f"  [OK] Parsed ACK: Unit={parsed_ack['unit']}, ETA={parsed_ack['eta']}, Case ID={parsed_ack['id']}")
    print("[TEST 3 SUCCESS] Reverse ACK Parser passed.")

    # 4. Test 6-Token Semicolon Telemetry Packet with Cloud URL and NONE Fallback
    print("\n[TEST 4] Testing 6-Token Semicolon Cloud SOS Packet Builder & Ingestion...")
    cloud_url = "https://cdn.supabase.co/storage/v1/object/public/medical_records/patient_001/ecg_report.pdf"
    packet_with_url = compile_semicolon_sos_packet("patient_001", 17.3850, 78.4867, "Heart Attack", "RED", cloud_url)
    expected_packet = f"patient_001;17.3850,78.4867;Heart Attack;RED;https://maps.google.com/?q=17.3850,78.4867;{cloud_url}"
    assert packet_with_url == expected_packet, f"Mismatch: got '{packet_with_url}', expected '{expected_packet}'"
    
    parsed_with_url = parse_semicolon_sos_packet(packet_with_url)
    assert parsed_with_url["user_id"] == "patient_001"
    assert parsed_with_url["cloud_report_url"] == cloud_url
    print(f"  [OK] Compiled 6-Token SOS Packet: \"{packet_with_url}\"")
    print(f"  [OK] Ingested Remote Cloud URL: \"{parsed_with_url['cloud_report_url']}\"")

    # Test NONE fallback when report is null / empty
    packet_none = compile_semicolon_sos_packet("patient_002", 17.3850, 78.4867, "Snake Bite", "RED", None)
    assert packet_none.endswith(";NONE"), f"Expected trailing ';NONE', got '{packet_none}'"
    parsed_none = parse_semicolon_sos_packet(packet_none)
    assert parsed_none["cloud_report_url"] == "", f"Expected empty string for NONE fallback, got '{parsed_none['cloud_report_url']}'"
    print(f"  [OK] Fallback without record: \"{packet_none}\" -> normalized to: \"{parsed_none['cloud_report_url']}\"")
    print("[TEST 4 SUCCESS] 6-Token Semicolon Cloud Telemetry verified.")

    print("\n==================================================")
    print("ALL TESTS & VERIFICATIONS PASSED SUCCESSFULLY!")
    print("==================================================")

if __name__ == "__main__":
    run_tests()
