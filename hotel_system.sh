#!/bin/bash

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
rooms_db="$script_dir/rooms.txt"
bookings_db="$script_dir/bookings.txt"

input_closed() {
    echo -e "\nInput closed. Exiting."
    exit 0
}


search_guest() { #prisha
    echo "Guest Search"

    read -r -p "Enter Guest Name or Booking ID: " search

    found=0

    while IFS=',' read -r id room guest phone email guests requests checkin checkout nights status
    do
        if [[ "$id" == "$search" || "$guest" == *"$search"* ]]; then
            echo "Booking ID: $id"
            echo "Guest Name: $guest"
            echo "Phone Number: $phone"
            echo "Email: $email"
            echo "Number of Guests: $guests"
            echo "Special Requests: $requests"
            echo "Room Number: $room"
            echo "Check-In: $checkin"
            echo "Check-Out: $checkout"
            echo "Status: $status"

            found=1
        fi
    done < "$bookings_db"

    if [[ $found -eq 0 ]]; then
        echo "No matching guest found."
    fi
}

init_db() {
    if [[ ! -f "$rooms_db" ]]; then
        cat <<EOF > "$rooms_db"
101,AC,2500
102,AC,2500
103,Non-AC,1500
104,Non-AC,1500
201,AC,3500
EOF
    fi
    if [[ ! -f "$bookings_db" ]]; then
        touch "$bookings_db"
    fi

    if [[ "$(head -n 1 "$rooms_db" | tr -cd ',' | wc -c)" -ne 2 ]]; then  # arnav
        echo "Error: $rooms_db is in the old format. Delete it and run again."  # arnav
        exit 1  # arnav
    fi  # arnav
    if [[ -s "$bookings_db" && "$(head -n 1 "$bookings_db" | tr -cd ',' | wc -c)" -ne 10 ]]; then  # arnav
        echo "Error: $bookings_db is in the old format. Delete it and run again."  # arnav
        exit 1  # arnav
    fi  # arnav
}

to_days() {
    local y=$((10#${1:6:4})) m=$((10#${1:3:2})) d=$((10#${1:0:2}))
    y=$(( y - (m <= 2) ))
    local era=$(( y / 400 ))
    local yoe=$(( y - era * 400 ))
    local doy=$(( (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1 ))
    local doe=$(( yoe * 365 + yoe / 4 - yoe / 100 + doy ))
    echo $(( era * 146097 + doe - 719468 ))
}

from_days() {
    local z=$(( $1 + 719468 ))
    local era=$(( z / 146097 ))
    local doe=$(( z - era * 146097 ))
    local yoe=$(( (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365 ))
    local doy=$(( doe - (365 * yoe + yoe / 4 - yoe / 100) ))
    local mp=$(( (5 * doy + 2) / 153 ))
    local d=$(( doy - (153 * mp + 2) / 5 + 1 ))
    local m=$(( mp < 10 ? mp + 3 : mp - 9 ))
    local y=$(( yoe + era * 400 + (m <= 2) ))
    printf "%02d-%02d-%04d\n" "$d" "$m" "$y"
}

add_nights() {
    from_days $(( $(to_days "$1") + $2 ))
}

valid_date() {
    local d="$1"
    if [[ ! "$d" =~ ^[0-9]{2}-[0-9]{2}-[0-9]{4}$ ]]; then
        return 1
    fi
    local day=$((10#${d:0:2}))  # arnav
    local month=$((10#${d:3:2}))  # arnav
    if (( day < 1 || day > 31 || month < 1 || month > 12 )); then  # arnav
        return 1  # arnav
    fi  # arnav
    [[ "$(add_nights "$d" 0)" == "$d" ]]
}

room_status() {
    awk -F',' -v r="$1" -v today="$(date +%Y%m%d)" '
        function ymd(d) { return (substr(d, 7, 4) substr(d, 4, 2) substr(d, 1, 2)) + 0 }
        $2 == r && $11 == "Checked-In" { occupied = 1 }
        $2 == r && $11 == "Pending" && ymd($8) <= today + 0 && today + 0 < ymd($9) { booked = 1 }
        END { print (occupied ? "Occupied" : (booked ? "Booked" : "Available")) }
    ' "$bookings_db"
}

find_clashes() {
    awk -F',' -v r="$1" -v s="$2" -v e="$3" '
        function ymd(d) { return (substr(d, 7, 4) substr(d, 4, 2) substr(d, 1, 2)) + 0 }
        $2 == r && ($11 == "Pending" || $11 == "Checked-In") && ymd(s) < ymd($9) && ymd($8) < ymd(e) {
            printf "  Booking #%s | Guest: %s | %s to %s | %s\n", $1, $3, $8, $9, $11
        }
    ' "$bookings_db"
}

next_booking_id() {
    awk -F',' '$1 + 0 > max { max = $1 + 0 } END { print max + 1 }' "$bookings_db"
}

get_booking() {
    awk -F',' -v id="$1" '$1 == id' "$bookings_db"
}

set_booking_status() {
    awk -F',' -v id="$1" -v s="$2" 'BEGIN {OFS=","} $1 == id {$11 = s} {print}' "$bookings_db" > "${bookings_db}.tmp" && mv "${bookings_db}.tmp" "$bookings_db"
}

list_bookings() {
    awk -F',' -v s="$1" '
        $11 == s {
            printf "Booking #%s | Room: %s | Guest: %s | %s to %s | Nights: %s\n", $1, $2, $3, $8, $9, $10
            found = 1
        }
        END { exit !found }
    ' "$bookings_db"
}

prompt_booking_id() {
    read -r -p "$1" booking_id
    if [[ ! "$booking_id" =~ ^[0-9]+$ ]]; then
        echo "Error: Booking ID must be digits only."
        return 1
    fi
    IFS=',' read -r b_id b_room b_guest b_phone b_email b_guests b_requests b_in b_out b_nights b_status <<< "$(get_booking "$booking_id")"
    if [[ -z "$b_id" ]]; then
        echo "Error: Booking #$booking_id does not exist."
        return 1
    fi
}

view_rooms() {
    echo -e "\nRoom Directory (status today): "
    printf "%-10s %-12s %-15s %-10s\n" "RoomNo" "Type" "Status" "Price/Night"
    while IFS=',' read -r room_no type price; do
        printf "%-10s %-12s %-15s %-10s\n" "$room_no" "$type" "$(room_status "$room_no")" "₹$price"
    done < "$rooms_db"
}

view_bookings() {  # arnav
    echo -e "\nAll Bookings: "  # arnav

    if [[ ! -s "$bookings_db" ]]; then  # arnav
        echo "No bookings yet."  # arnav
        return  # arnav
    fi  # arnav

    printf "%-5s %-6s %-15s %-12s %-20s %-10s %-20s %-12s %-12s %-7s %-12s\n" "ID" "Room" "Guest" "Phone" "Email" "Guests" "Requests" "Check-In" "Check-Out" "Nights" "Status" #prisha

    while IFS=',' read -r id room guest phone email guests requests checkin checkout nights status
    do
        printf "%-5s %-6s %-15s %-12s %-20s %-10s %-20s %-12s %-12s %-7s %-12s\n" "$id" "$room" "$guest" "$phone" "$email" "$guests" "$requests" "$checkin" "$checkout" "$nights" "$status"
    done < "$bookings_db"  # arnav & prisha
}

book_room() {
    view_rooms
    read -r -p "Enter Room Number to book: " room_no

    if [[ ! "$room_no" =~ ^[0-9]+$ ]]; then  # arnav
        echo "Error: Room number must be digits only."  # arnav
        return  # arnav
    fi  # arnav

    if ! grep -q "^${room_no}," "$rooms_db"; then
        echo "Error: Room $room_no does not exist."
        return
    fi

    read -r -p "Enter Guest Name: " guest_name
    if [[ -z "$guest_name" ]]; then
        echo "Error: Guest name cannot be empty."
        return
    fi
    if [[ "$guest_name" == *,* ]]; then
        echo "Error: Guest name cannot contain commas."
        return
    fi

    read -r -p "Enter Customer Phone Number: " phone
    if [[ ! "$phone" =~ ^[0-9]{10}$ ]]; then  
        echo "Error: Enter a valid 10-digit phone number."  # prisha
        return  
    fi  

    read -r -p "Enter Customer Email: " email
    if [[ "$email" != *@* || "$email" == *,* ]]; then  # prisha, arnav
        echo "Error: Email must contain @ and no commas."  # prisha
        return  
    fi  

    read -r -p "Enter Number of Guests: " guests
    if [[ ! "$guests" =~ ^[1-9][0-9]*$ ]]; then  
        echo "Error: Enter a valid number of guests."  # prisha
        return  
    fi  

    read -r -p "Enter Special Requests (if any): " requests # prisha
    if [[ -z "$requests" ]]; then
        requests="None"
    fi
    if [[ "$requests" == *,* ]]; then  # arnav
        echo "Error: Special requests cannot contain commas."  # arnav
        return  # arnav
    fi  # arnav

    while true; do
        read -r -p "Enter Check-In Date (DD-MM-YYYY): " checkin_date || [[ -n "$checkin_date" ]] || input_closed
        if valid_date "$checkin_date"; then
            break
        else
            echo "Invalid date! Please use DD-MM-YYYY (e.g., 25-11-2026)."
        fi
    done

    while true; do
        read -r -p "Enter Number of Nights: " nights || [[ -n "$nights" ]] || input_closed
        if [[ "$nights" =~ ^[1-9][0-9]*$ ]]; then
            break
        else
            echo "Invalid input! Enter a positive number."
        fi
    done

    checkout_date=$(add_nights "$checkin_date" "$nights")
    clashes=$(find_clashes "$room_no" "$checkin_date" "$checkout_date")
    if [[ -n "$clashes" ]]; then
        echo "Error: Room $room_no is already booked for part of $checkin_date to $checkout_date:"
        echo "$clashes"
        return
    fi

    booking_id=$(next_booking_id)
    echo "${booking_id},${room_no},${guest_name},${phone},${email},${guests},${requests},${checkin_date},${checkout_date},${nights},Pending" >> "$bookings_db"
    echo "Success! Booking #$booking_id: Room $room_no for $guest_name, $checkin_date to $checkout_date."
}

check_in() {
    echo -e "\nPending bookings: "  # arnav
    if ! list_bookings "Pending"; then
        echo "No pending bookings."  # arnav
        return
    fi

    prompt_booking_id "Enter Booking ID for Check-In: " || return
    if [[ "$b_status" != "Pending" ]]; then
        echo "Error: Booking #$b_id is $b_status, not Pending."
        return
    fi

    today=$(date +%d-%m-%Y)  # arnav
    if (( $(to_days "$today") < $(to_days "$b_in") )); then  # arnav
        echo "Error: Check-in for Booking #$b_id opens on $b_in."  # arnav
        return  # arnav
    fi  # arnav

    if [[ "$(room_status "$b_room")" == "Occupied" ]]; then
        echo "Error: Room $b_room is still occupied by another guest."
        return
    fi

    set_booking_status "$b_id" "Checked-In"
        if [[ $? -ne 0 ]]; then
        echo "Error: Could not save check-in."
        return 1
    fi

    printf '%s,%s,%s,IN\n' "$b_id" "$b_room" "$(date +%F)" >> "$stay_log" ||
        echo "Error: Could not record check-in for reporting." >&2
    echo "Success! $b_guest (Booking #$b_id) checked in to Room $b_room."
}

check_out() {  # arnav
    echo -e "\nGuests currently checked in: "  # arnav
    if ! list_bookings "Checked-In"; then
        echo "No guests checked in."  # arnav
        return
    fi

    prompt_booking_id "Enter Booking ID for Check-Out: " || return
    if [[ "$b_status" != "Checked-In" ]]; then
        echo "Error: Booking #$b_id is $b_status, not Checked-In."
        return
    fi

    price=$(grep "^${b_room}," "$rooms_db" | cut -d',' -f3)  # arnav
    total=$((b_nights * price))  # arnav

    echo -e "\nBILL"  # arnav
    echo "Guest : $b_guest"  # arnav
    echo "Room  : $b_room"  # arnav
    echo "Stay  : $b_in to $b_out"
    echo "Nights: $b_nights x ₹$price"  # arnav
    echo "Total : ₹$total"  # arnav

    set_booking_status "$b_id" "Checked-Out"  # arnav
        if [[ $? -ne 0 ]]; then
        echo "Error: Could not save checkout."
        return 1
    fi

    printf '%s,%s,%s,OUT,%s\n' \
        "$b_id" "$b_room" "$(date +%F)" "$total" >> "$stay_log" ||
        echo "Error: Could not record checkout for reporting." >&2
    echo "Room $b_room is now available."  # arnav
}

cancel_booking() {  # arnav
    echo -e "\nPending bookings: "
    if ! list_bookings "Pending"; then
        echo "No pending bookings."
        return
    fi

    prompt_booking_id "Enter Booking ID to cancel: " || return
    if [[ "$b_status" != "Pending" ]]; then
        echo "Error: Booking #$b_id is $b_status, not Pending."
        return
    fi

    set_booking_status "$b_id" "Cancelled"  # arnav
    echo "Booking #$b_id for Room $b_room cancelled."  # arnav
}

check_availability() {  # anvi
    local start end room_no type price clashes  # anvi

    read -r -p "Arrival date (DD-MM-YYYY): " start || return  # anvi
    read -r -p "Departure date (DD-MM-YYYY): " end || return  # anvi

    if ! valid_date "$start" || ! valid_date "$end"; then  # anvi
        echo "Error: Enter valid dates in DD-MM-YYYY format."  # anvi
        return 1  # anvi
    fi  # anvi

    if (( $(to_days "$start") >= $(to_days "$end") )); then  # anvi
        echo "Error: Departure must be after arrival."  # anvi
        return 1  # anvi
    fi  # anvi

    printf '\nAvailable rooms from %s to %s\n' "$start" "$end"  # anvi

    while IFS=',' read -r room_no type price; do  # anvi
        clashes=$(find_clashes "$room_no" "$start" "$end") || return 1  # anvi

        if [[ -z "$clashes" ]]; then  # anvi
            printf '%s,%s,Available,%s\n' "$room_no" "$type" "$price"  # anvi
        fi  # anvi
    done < "$rooms_db" |  # anvi
        grep -E '^[^,]+,[^,]+,Available,' |  # anvi
        awk -F, '  # anvi
            { printf "Room %s | %s | ₹%s per night\n", $1, $2, $4 }  # anvi
            END { if (NR == 0) print "No rooms available for these dates." }  # anvi
        '  # anvi
}  # anvi

daily_occupancy() {  # anvi
    local today total_rooms  # anvi
    today=$(date +%F) || return 1  # anvi
    total_rooms=$(awk 'NF { count++ } END { print count + 0 }' "$rooms_db")  # anvi

    awk -F, -v day="$today" -v rooms="$total_rooms" '  # anvi
        $3 <= day {  # anvi
            room[$1] = $2  # anvi
            event[$1] = $4  # anvi
        }  # anvi
        END {  # anvi
            for (id in event)  # anvi
                if (event[id] == "IN") occupied[room[id]] = 1  # anvi
            for (number in occupied) count++  # anvi
            printf "Occupied rooms: %d of %d\n", count, rooms  # anvi
            printf "Occupancy rate: %.2f%%\n", rooms ? 100 * count / rooms : 0  # anvi
        }  # anvi
    ' "$stay_log"  # anvi
}  # anvi

revenue_summary() {  # anvi
    local today  # anvi
    today=$(date +%F) || return 1  # anvi

    LC_ALL=C awk -F, -v day="$today" '  # anvi
        $3 == day && $4 == "OUT" { total += $5; bills++ }  # anvi
        END { printf "Today’s invoices: %d\nToday’s revenue: ₹%.2f\n", bills, total }  # anvi
    ' "$stay_log"  # anvi
}  # anvi


customer_feedback() {
    echo "Customer Feedback"
    read -r -p "Enter Booking ID: " id

    read -r -p "Enter Customer Name: " guest

    read -r -p "Rate your experience (1-5): " rating

    if [[ ! "$rating" =~ ^[1-5]$ ]]; then
        echo "Error: Rating must be between 1 and 5."
        return
    fi

    read -r -p "Enter your feedback: " feedback

    if [[ -z "$feedback" ]]; then
        echo "Error: Feedback cannot be empty."
        return
    fi

    if [[ "$feedback" == *,* || "$guest" == *,* ]]; then
        echo "Error: Commas are not allowed."
        return
    fi

    echo "$id,$guest,$rating,$feedback" >> feedback.txt

    echo "Thank you for your feedback!"
}


init_db
stay_log="$script_dir/stay_log.txt"
touch "$stay_log" || exit 1
while true; do
    echo -e "\nHotel Booking System: "
    echo "1. View Rooms"  # harshita
    echo "2. Book a Room"  # Harshita & prisha
    echo "3. Guest Check-In"  # harshita
    echo "4. Guest Check-Out"  # harshita
    echo "5. Cancel Booking"  # arnav
    echo "6. View All Bookings"  # arnav
    echo "7. Search guest" # prisha
    echo "8. Check Room Availability"
    echo "9. Daily Occupancy Rate"
    echo "10. Revenue Summary"
    echo "11. Customer feedback"
    echo "12. Exit"
    read -r -p "Choose an option [1-12]: " choice || [[ -n "$choice" ]] || input_closed

    case $choice in
        1) view_rooms ;;
        2) book_room ;;
        3) check_in ;;
        4) check_out ;;  # arnav
        5) cancel_booking ;;  # arnav
        6) view_bookings ;;  # arnav
        7) search_guest ;; #prisha
        8) check_availability ;;
        9) daily_occupancy ;;
        10) revenue_summary ;;
        11) customer_feedback ;;
        12) echo "Exiting system. Goodbye!"; exit 0 ;;
        *) echo "Invalid option. Please try again." ;;
    esac
done
