create table employee (
    employee_id serial primary key,
    full_name varchar(225),
    gender varchar(20) check (gender in ('Male', 'Female', 'Non-binary', 'Other')), -- check() to limit the values entered
    date_of_birth date,
    date_of_join date not null,
    job_title varchar(225),
    department varchar(225),
    email varchar(225) unique, -- unique prevents 2 people have the same email
    fixed_salary decimal(10,2) not null
);

create table phone (
    employee_id int references employee(employee_id) not null,
    phone_num varchar(20) not null, -- if an employee doesnt have one, just dont create a row in this table for them
    primary key (employee_id, phone_num)
);

create table allowance (
    allowance_id serial primary key,
    employee_id int references employee(employee_id) not null,
    pay_period date not null, -- format yyyy-mm-dd, when importing data, remember to align the format of data in csv
    meal decimal(10,2) default 0, -- default 0 in case the value is missing it treats the value as 0 instead of null, so the total allowance wont be null as well
    transport decimal(10,2) default 0, -- default 0 doesnt work -> NEED TO PUT 0 IN NULL CELL
    total_allowance decimal(10,2) generated always as (meal + transport) stored
    --column_name generated always as (formula) stored: when meal and transport entered in the table, it will automatically calculate the total and store the result in the table immediately.
);


create table payroll (
    pay_id serial primary key,
    employee_id int references employee(employee_id) not null,
    allowance_id int references allowance(allowance_id),
    pay_period date not null,
    working_day decimal(4,1) not null,
    unpaid_leave decimal(4,1) not null,
    total_pay_day decimal(4,1) generated always as (working_day - unpaid_leave) stored,
    total_salary decimal (10,2),
    gross_salary decimal (10,2),
    total_deduction decimal (10,2),
    net_salary decimal (10,2)
);



/* Import csv files into each tables for the first time. 
After the first period, just need to import allowance to generate allowance_id for payroll table. Then import payroll csv.
*/
COPY employee(full_name, gender, date_of_birth, date_of_join, job_title, department, email, fixed_salary)
FROM 'D:\1. Business Analytics\SQL\SQL_Project_Payroll_Database\csv files\employee.csv'
DELIMITER ','
CSV HEADER;

COPY phone
FROM 'D:\1. Business Analytics\SQL\SQL_Project_Payroll_Database\csv files\phone.csv'
DELIMITER ','
CSV HEADER;

COPY allowance(employee_id, pay_period, meal, transport)
FROM 'D:\1. Business Analytics\SQL\SQL_Project_Payroll_Database\csv files\allowance.csv'
DELIMITER ','
CSV HEADER;

COPY payroll(employee_id, pay_period, working_day, unpaid_leave)
FROM 'D:\1. Business Analytics\SQL\SQL_Project_Payroll_Database\csv files\payroll.csv'
DELIMITER ','
CSV HEADER;


--FIRST copy allowance_id generated for new pay period to payroll table first
update payroll
set 
    allowance_id = allowance.allowance_id
from allowance
where 
    payroll.employee_id = allowance.employee_id and
    payroll.pay_period = allowance.pay_period and
    payroll.allowance_id is null;

-- SECOND Calculate the remaining columns
update payroll
set 
    total_salary = sub.cal_salary,
    gross_salary = sub.cal_gross,
    total_deduction = sub.cal_gross * sub.deduction_rate,
    net_salary = sub.cal_gross * (1-sub.deduction_rate)
from (
    select
        payroll.pay_id,
        payroll.total_pay_day * employee.fixed_salary/52/40 as cal_salary,
        payroll.total_pay_day * employee.fixed_salary/52/40 + coalesce(allowance.total_allowance,0) as cal_gross,
        case
            when employee.fixed_salary <= 70000 then 0.25
                when employee.fixed_salary <= 95000 then 0.3
                else 0.4
            end as deduction_rate
    from payroll
        left join employee on payroll.employee_id = employee.employee_id
        left join allowance on payroll.allowance_id = allowance.allowance_id
    ) as sub
where payroll.pay_id = sub.pay_id and
    payroll.net_salary is null and
    payroll.pay_period = '2026-03-01'; -- pay_period is updated every period when running this query


-- double check the math
select 
    full_name, 
    pay_period, 
    net_salary 
from payroll
left join employee on payroll.employee_id = employee.employee_id
where net_salary <= 0;


select *
from payroll;




/* forgot to add 0 in allowance.transport 
-> after importing csv and run copy query, got null in total allowance, this query is to fix that
*/
update allowance
set meal = coalesce(meal, 0),
    transport = coalesce(transport, 0)
where meal is null or transport is null;

-- update contraint not null for allowance to avoid making mistake again
alter table allowance
    alter column meal set not null,
    alter column transport set not null;



TRUNCATE TABLE employee RESTART IDENTITY CASCADE; 

/* After importing csv to table, error in total allowance when transport in one row is null, 
the query copy doesnt check null just copy as is, dont want null in total allowance 
-> clear data in table employee using TRUNCATE TABLE employee RESTART IDENTITY CASCADE;
-> all children tables (with employee_id as foreign key) also deleted data
-> rerun query copy for employee, then other table, 
(remember to put 0 in any null cells in allowance csv because 
when running copy query it copies as is null to the table, total allowance cant be null (affected following calculations))
*/



/* WORKFLOW:
Step 1: update allowance csv with new period: add data in excel then save as csv then replace the existing csv in the folder.
Step 2: run copy query to import new allowance csv to allowance table to generate id.
Step 3: update payroll csv with new period: add data in excel then save as csv then replace the existing csv in the folder.
Step 4: run copy query to import new payroll csv to payroll table to generate id.
Step 5: run FIRST update query for payroll table to copy allowance_id
Step 6: run SECOND update query for payroll table to calculate the remaining calculated columns, 
        remember to update pay period in WHERE clause in query.
Step 7: run double check query 
Step 8: run query select * from payroll to see the table.
*/